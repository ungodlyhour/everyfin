// The page of a film, and back.
lightTrial('title', async ({ press, until }) => {
  const has = selector => !!document.querySelector(selector);
  await press('Down', 'Down');
  const open = await until('Enter', () => has('.detail .button.selected'));
  const back = await until('Back', () => has('.home .card.selected'));
  return { open, back };
});
