// What somebody could pass over at a moment. The rules are those of the app (offers.dart).
const TICKS = 1e7;
const SHORTEST = 3;
// Black and logos after the credits are shorter, and scenes and previews longer.
const CLOSING = 10;
const leads = [[50 * 60, 40], [40 * 60, 35], [10 * 60, 30]];

/** Goes along with one title. [actions] has what the person wants for each kind of part: `ask`, `skip` or `none`. */
export function watchOffers(parts, { actions, isEpisode }) {
  const segments = parts.map(({ Type, StartTicks, EndTicks }) => ({ type: Type, start: StartTicks / TICKS, end: EndTicks / TICKS }));
  let current = null;
  let wanted = null;
  let last = null;
  const wantedParts = segments.filter(({ type }) => actions[type] && actions[type] !== 'none');
  const find = (at) => wantedParts.filter((part) => part.start <= at && at < part.end).pop() || null;
  /** Whether nothing worth seeing comes after these credits. The [end] is 0 when nobody knows it. */
  const isLast = (part, end) => part.type === 'Outro' && end > 0 && part.end >= end - CLOSING && !segments.some((other) => other !== part && other.end > part.end);
  return {
    /** Whoever goes back into a part wants to see it. */
    jump(from, to) {
      const found = find(to);
      wanted = to < from || found === wanted ? found : null;
    },
    /** Returns what to offer [at] a place, or where to go without a question. When that [isLast], the title is over. */
    follow(at, { end, hasNext }) {
      const found = find(at);
      const action = found ? actions[found.type] || 'none' : 'none';
      const isNew = found && found !== current && found !== wanted && (last === null || last <= found.start);
      current = found;
      last = at;
      const isClosing = action !== 'none' && isLast(found, end);
      if (isNew && action === 'skip' && found.end - found.start >= 1) return { to: found.end, isLast: isClosing };
      const [, lead] = leads.find(([length]) => end >= length) || [];
      if (hasNext && (isClosing || (isEpisode && lead && end - at <= lead))) return { type: 'Next', to: null };
      if (action !== 'none' && found.end - at >= SHORTEST) return { type: found.type, offered: found.end, isLast: isClosing };
      return {};
    },
  };
}
