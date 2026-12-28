// What somebody has recorded and wants to have recorded. All of it follows from the guide, so nothing has to run for it.
import { Guide, TICKS } from './guide.js';

/** What begins the ID of a timer and of a recording, instead of that of the programme they are for. */
const [TIMER, RECORDING] = ['ec1d', 'ec2d'];
/** A recording of these is there already, and these will be recorded. */
const RECORDED = ['Great Bridges', 'The Quiet Forest', 'Summer Concert'];
const [PLANNED, RULE] = ['Harbour Lights', 'Night Ferry'];

const rename = (id, mark) => mark + id.slice(4);
const programmeOf = (id) => rename(id, 'ec0d');

export class Recordings {
  /** By the ID of the programme: since when it was wanted, and which rule wants it. */
  #wanted = new Map();
  #rules = new Map();
  #skipped = new Set();

  constructor(guide, channels, now) {
    Object.assign(this, { guide, channels, now });
    const { from, to } = Guide.reach(now());
    const shown = guide.list(null, from, to);
    for (const name of RECORDED) {
      const last = shown.findLast((programme) => programme.name === name && programme.end < now());
      if (last) this.#wanted.set(last.id, { since: from });
    }
    const next = shown.filter(({ name, start }) => name === PLANNED && start > now()).sort((a, b) => a.start - b.start)[0];
    if (next) this.#wanted.set(next.id, { since: from });
    const first = shown.find(({ name }) => name === RULE);
    this.addRule(this.offer(first.id));
  }

  /** What a server proposes for somebody who wants to record a programme. */
  offer(id) {
    const programme = this.guide.find(id);
    if (!programme) return null;
    const { Name, Overview, ChannelId, ChannelName, StartDate, EndDate } = this.guide.describe(programme);
    return {
      Id: rename(id, 'ec3d'),
      Type: 'SeriesTimer',
      Name,
      Overview,
      ChannelId,
      ChannelName,
      ProgramId: id,
      StartDate,
      EndDate,
      RecordAnyTime: true,
      RecordAnyChannel: false,
      RecordNewOnly: false,
      SkipEpisodesInLibrary: false,
      KeepUpTo: 0,
      KeepUntil: 'UntilDeleted',
      Days: ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'],
      DayPattern: 'Daily',
      Priority: 0,
      PrePaddingSeconds: 0,
      PostPaddingSeconds: 0,
      IsPrePaddingRequired: false,
      IsPostPaddingRequired: false,
      ParentPrimaryImageItemId: id,
      ParentPrimaryImageTag: 'try',
      ServiceName: 'Emby',
    };
  }

  addRule(rule) {
    this.#rules.set(rule.Id, { ...rule, since: this.now() });
    return rule.Id;
  }

  changeRule(id, rule) {
    const known = this.#rules.get(id);
    if (known) this.#rules.set(id, { ...known, ...rule, Id: id });
    return !!known;
  }

  dropRule(id) {
    return this.#rules.delete(id);
  }

  get rules() {
    return [...this.#rules.values()].map(({ since, ...rule }) => rule).sort((a, b) => a.Name.localeCompare(b.Name));
  }

  add(programmeId) {
    this.#skipped.delete(programmeId);
    this.#wanted.set(programmeId, { since: this.now() });
    return rename(programmeId, TIMER);
  }

  drop(timerId) {
    const id = programmeOf(timerId);
    this.#skipped.add(id);
    return this.#wanted.delete(id) || !!this.guide.find(id);
  }

  /** Everything that is wanted, with the programme it is for and since when it is being recorded. */
  #list() {
    const all = new Map([...this.#wanted].map(([id, { since }]) => [id, { programme: this.guide.find(id), since }]));
    for (const rule of this.#rules.values()) {
      const channels = rule.RecordAnyChannel ? null : [rule.ChannelId];
      for (const programme of this.guide.list(channels, rule.since, Guide.reach(this.now()).to)) {
        if (programme.name !== rule.Name || (rule.RecordNewOnly && programme.isRepeat) || this.#skipped.has(programme.id)) continue;
        all.set(programme.id, { programme, since: rule.since, rule: rule.Id });
      }
    }
    return [...all.values()].sort((a, b) => a.programme.start - b.programme.start);
  }

  #statusOf({ start, end }) {
    return this.now() < start ? 'New' : this.now() < end ? 'InProgress' : 'Completed';
  }

  /** What the guide says of a programme beyond what it is. */
  noteOf(id) {
    const wanted = this.#list().find(({ programme }) => programme.id === id);
    if (!wanted || this.now() > wanted.programme.end) return {};
    return { TimerId: rename(id, TIMER), Status: this.#statusOf(wanted.programme), ...(wanted.rule && { SeriesTimerId: wanted.rule }) };
  }

  /** [isActive] are those being recorded now, and [isScheduled] those that are still to come. */
  timers({ isActive, isScheduled, seriesTimerId } = {}) {
    return this.#list()
      .map(({ programme, rule }) => {
        const said = { ...this.guide.describe(programme), ...this.noteOf(programme.id) };
        const { Id, Name, Overview, ChannelId, ChannelName, ChannelPrimaryImageTag, StartDate, EndDate, RunTimeTicks } = said;
        return {
          ...{ Id: rename(Id, TIMER), Type: 'Timer', Status: this.#statusOf(programme), ProgramId: Id, ProgramInfo: said, Name, Overview, ChannelId, ChannelName },
          ...{ ChannelPrimaryImageTag, StartDate, EndDate, RunTimeTicks, PrePaddingSeconds: 0, PostPaddingSeconds: 0, KeepUntil: 'UntilDeleted', ServiceName: 'Emby' },
          ...(rule && { SeriesTimerId: rule }),
        };
      })
      .filter(({ Status }) => Status !== 'Completed' && (isActive === undefined || (Status === 'InProgress') === isActive) && (!isScheduled || Status === 'New'))
      .filter(({ SeriesTimerId }) => !seriesTimerId || SeriesTimerId === seriesTimerId);
  }

  /** What there is to watch, the newest first. */
  get made() {
    return this.#list()
      .filter(({ programme }) => programme.start <= this.now())
      .map(({ programme, since }) => ({ programme, began: Math.max(programme.start, since), isRunning: programme.end > this.now() }))
      .filter(({ began, programme }) => began < programme.end)
      .reverse();
  }

  describe({ programme, began, isRunning }) {
    const { ParentId, ChannelId, Type, ...said } = this.guide.describe(programme);
    const id = rename(programme.id, RECORDING);
    const ticks = isRunning ? {} : { RunTimeTicks: (programme.end - began) * TICKS };
    const { RunTimeTicks, ...rest } = said;
    return {
      ...rest,
      ...ticks,
      ...(isRunning && this.noteOf(programme.id)),
      Id: id,
      Type: 'Recording',
      IsFolder: false,
      Status: isRunning ? 'InProgress' : 'Completed',
      DateCreated: new Date(began).toISOString(),
      LocationType: 'FileSystem',
      VideoType: 'VideoFile',
      CanDelete: !isRunning,
      Pictures: this.guide.picturesOf(programme.name),
      Source: { Protocol: 'File', Id: id, Type: isRunning ? 'Placeholder' : 'Default', Container: 'ts', Name: said.Name, SupportsTranscoding: true, VideoType: 'VideoFile', MediaStreams: [], ...ticks },
    };
  }

  /** The recording with this ID. */
  find(id) {
    return id.startsWith(RECORDING) ? (this.made.find(({ programme }) => rename(programme.id, RECORDING) === id) ?? null) : null;
  }

  remove(id) {
    this.#skipped.add(programmeOf(id));
    return this.#wanted.delete(programmeOf(id));
  }
}
