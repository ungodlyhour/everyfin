/** The groups of a pretended server. Each [line] to an app is one member, and says in its address who that is. */
export class Groups {
  constructor({ lines, people, now = Date.now }) {
    Object.assign(this, { lines, people, now, all: [], asked: [] });
  }

  /** Whoever asks is the last that came with this token. */
  #find(headers) {
    const person = this.people.find(({ token }) => (headers.authorization ?? '').includes(token));
    const line = [...this.lines].findLast(({ address }) => address.includes(person.token));
    return { person, line };
  }

  #time(ahead = 0) { return new Date(this.now() + ahead).toISOString(); }

  describe({ id, name, state, members }) {
    return { GroupId: id, GroupName: name, State: state, Participants: [...new Set(members.map(({ person }) => person.Name))], LastUpdatedAt: this.#time() };
  }

  #tell(members, group, Type, Data) {
    for (const { line } of members) line.say({ MessageType: 'SyncPlayGroupUpdate', Data: { GroupId: group.id, Type, Data } });
  }

  #order(members, group, Command, ahead = 0) {
    const Data = { GroupId: group.id, PlaylistItemId: group.queue[group.index]?.PlaylistItemId, Command, PositionTicks: group.at, When: this.#time(ahead), EmittedAt: this.#time() };
    for (const { line } of members) line.say({ MessageType: 'SyncPlayCommand', Data });
  }

  /** Where everybody is by now. */
  #settle(group) {
    if (group.state === 'Playing') group.at += Math.max(0, this.now() - group.since) * 10000;
    group.since = this.now();
  }

  #show(group, state, Reason) {
    if (state === group.state) return;
    group.state = state;
    this.#tell(group.members, group, 'StateUpdate', { State: state, Reason });
  }

  #play(group, Reason) {
    this.#settle(group);
    group.since = this.now() + AHEAD;
    this.#show(group, 'Playing', Reason);
    this.#order(group.members, group, 'Unpause', AHEAD);
  }

  #queue(group, members, Reason) {
    this.#tell(members, group, 'PlayQueue', { Reason, LastUpdate: this.#time(), Playlist: group.queue, PlayingItemIndex: group.index, StartPositionTicks: group.at, ShuffleMode: 'Sorted', RepeatMode: 'RepeatNone' });
  }

  /** Nobody goes on before all of them are ready. */
  #await(group, members, Reason) {
    for (const member of members) member.isWaited = true;
    this.#show(group, 'Waiting', Reason);
  }

  #leave(member) {
    const group = this.all.find(({ members }) => members.includes(member));
    if (!group) return;
    group.members = group.members.filter(one => one !== member);
    if (!group.members.length) this.all = this.all.filter(one => one !== group);
    this.#tell(group.members, group, 'UserLeft', member.person.Name);
    if (group.state === 'Waiting') this.#goOn(group);
  }

  #goOn(group) {
    if (group.members.some(member => member.isWaited && !member.isIgnored)) return;
    if (group.isGoingOn) return this.#play(group, 'Ready');
    this.#show(group, 'Paused', 'Ready');
    this.#order(group.members, group, 'Pause');
  }

  #join(group, who) {
    const member = { ...who, isWaited: false };
    group.members.push(member);
    this.#tell([member], group, 'GroupJoined', this.describe(group));
    const others = group.members.filter(one => one !== member);
    this.#tell(others, group, 'UserJoined', who.person.Name);
    if (!group.queue.length) return;
    if (group.state === 'Playing' || group.state === 'Paused') group.isGoingOn = group.state === 'Playing';
    this.#settle(group);
    this.#queue(group, [member], 'NewPlaylist');
    this.#await(group, [member], 'UserJoined');
    this.#order(others, group, 'Pause');
  }

  /** Returns what the server answers, or nothing where this is not about a group. */
  answer({ method, path, headers, body }) {
    const [, api, what] = path.split('/');
    if (api !== 'SyncPlay') return;
    this.sweep();
    const who = this.#find(headers);
    this.asked.push({ what, who: who.person.Name, body, at: this.now() });
    if (what === 'List') return this.all.map(group => this.describe(group));
    const group = this.all.find(({ members }) => members.some(({ line }) => line === who.line));
    if (method === 'GET') return this.describe(this.all.find(({ id }) => id === what));
    const member = group?.members.find(({ line }) => line === who.line);
    if (what === 'New' || what === 'Join') {
      if (member) this.#leave(member);
      const old = this.all.find(({ id }) => id === body.GroupId);
      if (what === 'Join' && !old) {
        who.line.say({ MessageType: 'SyncPlayGroupUpdate', Data: { GroupId: '', Type: 'GroupDoesNotExist', Data: '' } });
        return null;
      }
      if (!old) this.all.push({ id: 'g' + this.asked.length, name: body.GroupName, state: 'Idle', members: [], queue: [], index: 0, at: 0, since: 0 });
      this.#join(old ?? this.all.at(-1), who);
      return null;
    }
    if (what === 'Leave') {
      if (member) this.#leave(member);
      return null;
    }
    if (!group) return { status: 403 };
    this.#settle(group);
    switch (what) {
      case 'SetNewQueue':
        if (this.refuses?.(body)) return null;
        group.queue = body.PlayingQueue.map((ItemId, i) => ({ ItemId, PlaylistItemId: `${this.asked.length}-${i}` }));
        Object.assign(group, { index: body.PlayingItemPosition, at: body.StartPositionTicks, isGoingOn: true });
        this.#queue(group, group.members, 'NewPlaylist');
        this.#await(group, group.members, 'NewPlaylist');
        break;
      case 'NextItem':
      case 'PreviousItem':
      case 'SetPlaylistItem':
        if (what === 'NextItem' && body.PlaylistItemId !== group.queue[group.index].PlaylistItemId) break;
        group.index = what === 'SetPlaylistItem' ? group.queue.findIndex(one => one.PlaylistItemId === body.PlaylistItemId) : group.index + (what === 'NextItem' ? 1 : -1);
        Object.assign(group, { at: 0, isGoingOn: true });
        this.#queue(group, group.members, what === 'SetPlaylistItem' ? 'SetCurrentItem' : what);
        this.#await(group, group.members, what);
        break;
      case 'Ready':
        member.isWaited = false;
        if (group.state === 'Waiting') this.#goOn(group);
        // Whoever is ready while the others play or stand hears where.
        else if (group.state === 'Playing') this.#order([member], group, 'Unpause');
        else this.#order([member], group, 'Pause');
        break;
      case 'Buffering':
        if (group.state !== 'Waiting') group.isGoingOn = group.state === 'Playing';
        group.at = body.PositionTicks;
        this.#await(group, [member], 'Buffer');
        this.#order(group.members.filter(one => one !== member), group, 'Pause');
        break;
      case 'SetIgnoreWait':
        member.isIgnored = body.IgnoreWait;
        if (group.state === 'Waiting') this.#goOn(group);
        break;
      case 'Unpause':
        if (group.state === 'Waiting') group.isGoingOn = true;
        else this.#play(group, 'Unpause');
        break;
      case 'Pause':
        group.isGoingOn = false;
        if (group.state === 'Waiting') break;
        this.#show(group, 'Paused', 'Pause');
        this.#order(group.members, group, 'Pause');
        break;
      case 'Seek':
        if (group.state !== 'Waiting') group.isGoingOn = group.state === 'Playing';
        group.at = body.PositionTicks;
        this.#await(group, group.members, 'Seek');
        this.#order(group.members, group, 'Seek');
        break;
      case 'Ping':
        break;
      default:
        throw Error('No group does ' + what);
    }
    return null;
  }

  /** The server lets go of whoever it no longer hears. */
  sweep() {
    for (const member of this.all.flatMap(({ members }) => members)) if (!this.lines.has(member.line)) this.#leave(member);
  }
}

/** Time for the order to get to everybody, in milliseconds. */
const AHEAD = 500;
