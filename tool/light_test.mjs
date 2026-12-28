// The light that the app gives to the room on the start page (site/public/light.js), with a clock of its own.
import assert from 'node:assert/strict';
import { suite, test } from 'node:test';
import { Light, toLight } from '../site/public/light.js';

const [BLACK, WHITE, GREY] = [[0, 0, 0], [255, 255, 255], [64, 64, 72]];
const [SCREEN, FILM] = [1000 / 60, 1000 / 24];
const both = (colour) => [colour, colour];

/** A room, in which [show] has something on the screen for so many milliseconds: a film with 24 pictures a second, or one that [isStill]. */
function openRoom({ gap = SCREEN } = {}) {
  let [time, seen, looks, waiting] = [0, both(BLACK), 0, []];
  globalThis.requestAnimationFrame = (step) => waiting.push(step);
  const paint = [];
  const paper = { fillRect(left) { paint[left / 2] = this.fillStyle.match(/\d+/g).map(Number); } };
  const light = new Light(paper, () => {
    looks++;
    return seen;
  });
  const show = (colours, duration, { isStill = false } = {}) => {
    const drawn = [];
    seen = colours;
    light.wake();
    const end = time + duration;
    for (let next = time + FILM; time < end - 1; ) {
      time += gap;
      if (!isStill && time >= next) {
        light.wake();
        next += FILM;
      }
      const steps = waiting;
      waiting = [];
      steps.forEach((step) => step(time));
      drawn.push({ time: time - (end - duration), light: paint.flat() });
    }
    return drawn;
  };
  return { show, count: () => looks, isResting: () => !waiting.length };
}
const top = (drawn) => Math.max(...drawn.flatMap(({ light }) => light));
const steps = (drawn) => drawn.slice(1).map(({ light }, at) => Math.max(...light.map((part, side) => Math.abs(part - drawn[at].light[side]))));

suite('The light of the room', () => {
  for (const [name, from, to] of [['bright', BLACK, WHITE], ['dark', WHITE, BLACK], ['of another colour', [200, 90, 20], [20, 90, 200]]]) {
    test(`has followed a cut by nine tenths after 0.4 seconds, without a step, when it gets ${name}`, () => {
      const { show } = openRoom();
      const before = show(both(from), 1500).at(-1);
      const drawn = show(both(to), 1500);
      const goal = both(to).flatMap(toLight);
      const side = goal.map((part, at) => Math.abs(part - before.light[at]));
      const most = side.indexOf(Math.max(...side));
      const { time } = drawn.find(({ light }) => Math.abs(light[most] - goal[most]) <= side[most] / 10);
      assert.ok(time > 150 && time <= 400, `${time}`);
      assert.ok(Math.max(...steps([before, ...drawn])) < side[most] / 8);
      assert.ok(Math.max(...drawn.at(-1).light.map((part, at) => Math.abs(part - goal[at]))) < 2);
    });
  }

  test('is dark when the film is black', () => {
    assert.ok(top(openRoom().show(both(BLACK), 500)) < 20);
  });

  test('has each side of the room follow its side of the screen', () => {
    const { light } = openRoom().show([[220, 40, 20], [20, 40, 220]], 500).at(-1);
    assert.ok(light[0] > 5 * light[2] && light[5] > 5 * light[3], `${light}`);
  });

  test('does not show that a film flickers', () => {
    const { show } = openRoom();
    show(both(GREY), 1000);
    const all = Array.from({ length: 30 }, (_, at) => show(both(at % 2 ? GREY : GREY.map((part) => part + 12)), FILM)).flat().slice(30);
    for (const side of [0, 1, 2]) {
      const parts = all.map(({ light }) => light[side]);
      assert.ok(Math.max(...parts) - Math.min(...parts) < 8);
    }
  });

  test('does not dazzle when there is a flash', () => {
    const { show } = openRoom();
    const before = top(show(both(BLACK), 1000));
    const drawn = [...show(both(WHITE), 2 * FILM), ...show(both(BLACK), 1000)];
    assert.ok(top(drawn) < before + (Math.max(...toLight(WHITE)) - before) * 0.4, `${top(drawn)}`);
    assert.equal(top(drawn.slice(-1)), before);
  });

  test('has no step where the browser was late with a picture', () => {
    const { show } = openRoom({ gap: 45 });
    show(both(BLACK), 1000);
    assert.ok(Math.max(...steps(show(both(WHITE), 500))) < 45);
  });

  test('computes nothing while nothing changes', () => {
    const { show, count, isResting } = openRoom();
    show(both(GREY), 1500, { isStill: true });
    const looks = count();
    assert.ok(isResting() && looks <= 3, `${looks}`);
    show(both(GREY), 1500, { isStill: true });
    assert.ok(isResting() && count() - looks <= 3);
  });

  test('looks about ten times a second while a film plays', () => {
    const { show, count } = openRoom();
    show(both(GREY), 2000);
    assert.ok(count() > 14 && count() < 26, `${count()}`);
  });

  test('stays as it is while nobody wants it', () => {
    const { show, isResting } = openRoom();
    const { light } = show(both([200, 90, 20]), 1500).at(-1);
    assert.deepEqual(show(undefined, 1000, { isStill: true }).at(-1).light, light);
    assert.ok(isResting());
  });

  test('has hardly any colour where nobody may see the screen, and is not dark', () => {
    const { light } = openRoom().show(null, 500).at(-1);
    assert.ok(Math.min(...light) > 60 && Math.max(...light) - Math.min(...light) < 80, `${light}`);
  });

  test('stands still for good where the browser does not keep up', () => {
    const { show, count, isResting } = openRoom({ gap: 60 });
    const colours = (at) => both(at % 2 ? [200, 90, 20] : [20, 90, 200]);
    for (let at = 0; at < 8; at++) show(colours(at), 500);
    const looks = count();
    const { light } = show(colours(1), 1000).at(-1);
    assert.deepEqual([count(), isResting()], [looks, true]);
    assert.deepEqual(light, openRoom().show(null, 1000).at(-1).light);
  });
});
