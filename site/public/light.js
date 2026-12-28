// The light that the app gives to the room, see live.js. It follows the left and the right half of the screen, so quickly that a cut
// is in the room with the film, and so softly that nobody sees a step. While the screen stands still, nothing is computed or drawn.

/** In milliseconds: how often to look at the screen while it moves, how often right after a cut, and how long the app may take until
    what it draws can be seen. */
const [LOOK, HURRY, SETTLE] = [90, 40, 120];
/** In milliseconds: how fast the light gets darker, how fast brighter, which dazzles, and how fast it follows what is hardly more
    than a flicker. It has made nine tenths of its way after five times that. */
const [DARKER, BRIGHTER, FLICKER] = [45, 54, 100];
/** So far apart, of 255, are two pictures at least, so little is nothing new, and so little nobody sees. */
const [CUT, SAME, SEEN] = [24, 3, .5];
/** The browser is late when it draws so few pictures in so many milliseconds. So often in a row, and the light in the room stands still. */
const [PICTURES, TIME, LATE] = [12, 500, 3];
/** No picture of the room is further from the last one than so many milliseconds, however late it comes: that would be a step. A pause
    longer than the second one is none of the light, but of the whole page. */
const [STEP, PAUSE] = [34, 1000];

/** What a TV gives even where it shows black. */
const DARK = [5, 5, 6];
/** Of the whole light of the room: what there is of it by a black screen, what by a white one, and by how much of 255 most of that is reached. */
const [LEAST, MOST, SOON] = [.05, .9, 40];
/** For whoever may not see the screen: some light, of hardly any colour. */
const SOME = [26, 28, 34];

/** A colour of the screen as the light that it gives, for a picture of the room with hardly any colour. */
export function toLight(colour) {
  const all = colour.map((part, at) => part + DARK[at]);
  const most = Math.max(...all);
  const strength = MOST - (MOST - LEAST) * Math.exp((Math.max(...DARK) - most) / SOON);
  return all.map((part) => 255 * strength * (part / most) ** 1.6);
}

const farthest = (some, others) => Math.max(...some.map((part, at) => Math.abs(part - others[at])));

export class Light {
  #paper;
  #look;
  /** Where the light goes, and three that go there one after the other, of which the last one is in the room. So it neither starts nor
      ends at once. */
  #goal;
  #way;
  #drawn;
  #isNew = false;
  #isRunning = false;
  /** When there was something new, when the last look at it was, and when the last picture was drawn. */
  #news = 0;
  #looked = -Infinity;
  #last = 0;
  #count = 0;
  #since = 0;
  #late = 0;
  #isCalm = false;

  /** [paper] is what the room is lit with, four points wide. [look] has the colours of both halves of the screen, null when nobody may
      know them, and nothing as long as the light is to stay as it is. */
  constructor(paper, look) {
    [this.#paper, this.#look] = [paper, look];
  }

  /** Something new may be on the screen. */
  wake() {
    this.#isNew = true;
    if (!this.#isRunning && !this.#isCalm) {
      this.#isRunning = true;
      requestAnimationFrame(this.#step);
    }
  }

  #step = (time) => {
    const isFirst = time - this.#last > PAUSE;
    if (this.#isNew) {
      [this.#isNew, this.#news] = [false, time];
    }
    const isDue = !this.#isCalm && this.#looked < this.#news + SETTLE;
    const isCut = this.#way && farthest(this.#goal, this.#way[2]) > CUT;
    let isStill = false;
    if (isDue && time - this.#looked >= (isCut ? HURRY : LOOK) - 4) {
      this.#looked = time;
      const seen = this.#look();
      isStill = seen === undefined;
      if (!isStill) {
        this.#follow((seen ?? [SOME, SOME]).flatMap(toLight));
      }
    }
    const isThere = !this.#way || this.#glide(isFirst ? 0 : Math.min(STEP, time - this.#last));
    this.#draw();
    this.#last = time;
    if (isStill || (isThere && !isDue)) {
      this.#isRunning = false;
      this.#count = 0;
      return;
    }

    this.#watch(time, isFirst);
    requestAnimationFrame(this.#step);
  };

  #follow(goal) {
    this.#way ??= [goal, goal, goal];
    // What a film trembles by is not worth a new picture of the room.
    if (!this.#goal || farthest(goal, this.#goal) > SAME) {
      this.#goal = goal;
      // A flash is over: what it has set in motion does not go on.
      const now = this.#way[2];
      this.#way = this.#way.map((some) => some.map((part, at) => ((goal[at] - now[at]) * (part - now[at]) < 0 ? now[at] : part)));
    }
  }

  /** A step of [time] milliseconds. True when there is nowhere left to go. */
  #glide(time) {
    if (this.#way.every((some) => farthest(this.#goal, some) < SEEN)) {
      this.#way = this.#way.map(() => this.#goal);
      return true;
    }

    const now = this.#way[2];
    const far = farthest(this.#goal, now);
    const quick = Math.max(...this.#goal) > Math.max(...now) ? BRIGHTER : DARKER;
    const share = 1 - Math.exp(-time / (quick + (FLICKER - quick) * Math.max(0, 1 - far / CUT)));
    let to = this.#goal;
    this.#way = this.#way.map((some) => (to = some.map((part, at) => part + (to[at] - part) * share)));
    return false;
  }

  #draw() {
    const colours = this.#way && [0, 3].map((at) => `rgb(${this.#way[2].slice(at, at + 3).map(Math.round).join(' ')})`);
    if (!colours || `${colours}` === this.#drawn) {
      return;
    }

    this.#drawn = `${colours}`;
    colours.forEach((colour, at) => {
      this.#paper.fillStyle = colour;
      this.#paper.fillRect(at * 2, 0, 2, 1);
    });
  }

  /** Without a graphics card so much light is a lot of work, and what is in the TV comes first. */
  #watch(time, isFirst) {
    if (isFirst || !this.#count) {
      [this.#count, this.#since] = [1, time];
    } else if (++this.#count > PICTURES) {
      this.#late = time - this.#since > TIME ? this.#late + 1 : 0;
      this.#count = 0;
      if (this.#late === LATE) {
        this.#isCalm = true;
        this.#goal = [SOME, SOME].flatMap(toLight);
      }
    }
  }
}
