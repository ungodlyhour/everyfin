// What somebody has recorded and wants to have recorded. What is wanted follows from the guide and the clock, so nothing has to run
// for it. As soon as somebody changes their mind, what there is by then is written down, and stays.
import { Guide, TICKS } from './guide.js';

const SECOND = 1000;

/** What begins the ID of a timer and of a recording, instead of that of the programme they are for. */
const [TIMER, RECORDING] = ['ec1d', 'ec2d'];
/** A recording of these is there already, and these will be recorded. */
const RECORDED = ['Great Bridges', 'The Quiet Forest', 'Summer Concert'];
const [PLANNED, RULE] = ['Harbour Lights', 'Night Ferry'];
/** Whoever has it begin early must still find it planned, and not already under way. */
const PLANNED_AHEAD = 15 * 60 * SECOND;

const rename = (id, mark) => mark + id.slice(4);
/** The time of the day, by the clock of whoever looks. */
const readClock = (moment) => new Date(moment).toTimeString().slice(0, 5);
const programmeOf = (id) => rename(id, 'ec0d');

export class Recordings {
  /** By the ID of the programme: since when it was wanted, what somebody chose for this one alone, and what was made of it for good. */
  #wanted = new Map();
  #choices = new Map();
  #kept = new Map();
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
    const next = shown.filter(({ name, start }) => name === PLANNED && start > now() + PLANNED_AHEAD).sort((a, b) => a.start - b.start)[0];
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
    if (known) this.#settle(() => this.#rules.set(id, { ...known, ...rule, Id: id }));
    return !!known;
  }

  dropRule(id) {
    this.#settle(() => this.#rules.delete(id));
  }

  get rules() {
    return [...this.#rules.values()].map(({ since, ...rule }) => rule).sort((a, b) => a.Name.localeCompare(b.Name));
  }

  /** Whoever stopped one and wants it after all goes on with it. */
  add(programmeId, choice = {}) {
    this.#skipped.delete(programmeId);
    this.#wanted.set(programmeId, { since: this.#kept.get(programmeId)?.began ?? this.now() });
    this.#kept.delete(programmeId);
    this.#choose(programmeId, choice);
    return rename(programmeId, TIMER);
  }

  change(timerId, choice) {
    const id = programmeOf(timerId);
    if (!this.#list().some(({ programme }) => programme.id === id)) return false;
    this.#settle(() => this.#choose(id, choice));
    return true;
  }

  #choose(id, { PrePaddingSeconds = 0, PostPaddingSeconds = 0 }) {
    this.#choices.set(id, { PrePaddingSeconds, PostPaddingSeconds });
  }

  drop(timerId) {
    this.#settle(() => this.#leaveOut(programmeOf(timerId)));
  }

  #leaveOut(id) {
    this.#skipped.add(id);
    this.#wanted.delete(id);
    this.#choices.delete(id);
  }

  /** Has [change] change what is wanted. Whatever is over by then, or ends with it, stays as it is. */
  #settle(change) {
    const before = this.#begun;
    change();
    const still = new Set(this.#list().map(({ programme }) => programme.id));
    for (const one of before) {
      const { id } = one.programme;
      if (one.until <= this.now() || !still.has(id)) this.#kept.set(id, { ...one, until: Math.min(one.until, this.now()) });
    }
  }

  /** What becomes of a [programme], with a while before and after it. */
  #plan(programme, since, rule) {
    const { PrePaddingSeconds, PostPaddingSeconds } = this.#choices.get(programme.id) ?? rule ?? { PrePaddingSeconds: 0, PostPaddingSeconds: 0 };
    const [from, until] = [programme.start - PrePaddingSeconds * SECOND, programme.end + PostPaddingSeconds * SECOND];
    return { programme, from, until, began: Math.max(from, since), PrePaddingSeconds, PostPaddingSeconds, rule: rule?.Id };
  }

  /** Everything that is wanted and not settled, in the order of the guide. */
  #list() {
    const all = new Map([...this.#wanted].map(([id, { since }]) => [id, this.#plan(this.guide.find(id), since)]));
    for (const rule of this.#rules.values()) {
      const channels = rule.RecordAnyChannel ? null : [rule.ChannelId];
      for (const programme of this.guide.list(channels, rule.since, Guide.reach(this.now()).to)) {
        const isWanted = programme.name === rule.Name && !(rule.RecordNewOnly && programme.isRepeat) && (rule.RecordAnyTime || readClock(programme.start) === readClock(rule.StartDate));
        if (!isWanted || this.#skipped.has(programme.id)) continue;
        all.set(programme.id, this.#plan(programme, rule.since, rule));
      }
    }
    return [...all.values()].filter(({ programme }) => !this.#kept.has(programme.id)).sort((a, b) => a.programme.start - b.programme.start);
  }

  /** What of that there is by now. */
  get #begun() {
    return this.#list().filter(({ began, until }) => began <= this.now() && began < until);
  }

  #statusOf({ from, until }) {
    return this.now() < from ? 'New' : this.now() < until ? 'InProgress' : 'Completed';
  }

  /** What the guide says of a programme beyond what it is. */
  noteOf(id) {
    const wanted = this.#list().find(({ programme }) => programme.id === id);
    if (!wanted || this.now() > wanted.until) return {};
    return { TimerId: rename(id, TIMER), Status: this.#statusOf(wanted), ...(wanted.rule && { SeriesTimerId: wanted.rule }) };
  }

  /** [isActive] are those being recorded now, and [isScheduled] those that are still to come. */
  timers({ isActive, isScheduled, seriesTimerId } = {}) {
    return this.#list()
      .map(({ programme, rule, PrePaddingSeconds, PostPaddingSeconds, ...plan }) => {
        const said = { ...this.guide.describe(programme), ...this.noteOf(programme.id) };
        const { Id, Name, Overview, ChannelId, ChannelName, ChannelPrimaryImageTag, StartDate, EndDate, RunTimeTicks } = said;
        return {
          ...{ Id: rename(Id, TIMER), Type: 'Timer', Status: this.#statusOf(plan), ProgramId: Id, ProgramInfo: said, Name, Overview, ChannelId, ChannelName },
          ...{ ChannelPrimaryImageTag, StartDate, EndDate, RunTimeTicks, PrePaddingSeconds, PostPaddingSeconds, KeepUntil: 'UntilDeleted', ServiceName: 'Emby' },
          ...(rule && { SeriesTimerId: rule }),
        };
      })
      .filter(({ Status }) => Status !== 'Completed' && (isActive === undefined || (Status === 'InProgress') === isActive) && (!isScheduled || Status === 'New'))
      .filter(({ SeriesTimerId }) => !seriesTimerId || SeriesTimerId === seriesTimerId);
  }

  /** What there is to watch, the newest first. */
  get made() {
    return [...this.#begun, ...this.#kept.values()]
      .map((one) => ({ ...one, isRunning: one.until > this.now() }))
      .sort((a, b) => b.programme.start - a.programme.start);
  }

  describe({ programme, began, until, isRunning }) {
    const { ParentId, ChannelId, Type, ...said } = this.guide.describe(programme);
    const id = rename(programme.id, RECORDING);
    const ticks = isRunning ? {} : { RunTimeTicks: (until - began) * TICKS };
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
    this.#leaveOut(programmeOf(id));
    this.#kept.delete(programmeOf(id));
  }
}
