// The page with the keys of a TV, for whoever gets that far with the remote.
const usual = { down: 'Down', right: 'Right', ok: 'Enter' };

/** Types [text] with a real keyboard and presses the last key of the last row. */
export async function enter({ press, type, see, names: { down, right, ok } = usual }, text) {
  await see('.typing .selected');
  await type(text);
  await press(down, down, down, down, right, right, right, right, ok);
}

/** From the first page to home, as the first person that the server at [origin] has. */
export async function signIn(hands, origin, password = 'films') {
  const { press, see, names: { ok } = usual } = hands;
  await see('.address .selected');
  await press(ok);
  await enter(hands, origin);
  await see('.sign-in .avatar');
  await press(ok);
  await enter(hands, password);
}
