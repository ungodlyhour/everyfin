part of 'pages.dart';

/// Puts into [note] what [write] adds to it, unless it says [what] already. A button in it keeps the highlight then, and
/// the fins begin only once.
void _fill(web.HTMLElement note, String what, Action write) {
  if (note.getAttribute('data-says') == what) return;
  note
    ..setAttribute('data-says', what)
    ..textContent = '';
  write();
}

/// What is to be here is on its way: LoadingPanel in the client.
void _await(web.HTMLElement note) => _fill(note, 'waiting', () => waiting(note));

/// A picture that fills the page is on its way.
web.HTMLElement _waitingPicture(Page page) => waiting(page.root)..classList.add('large');

/// A few words where a list would be. Without any there is nothing in its place.
void _say(web.HTMLElement note, String words) => _fill(note, words, () => note.textContent = words);

/// The same below a sign. There is nothing to do about it, so it never lights up.
void _sayWith(web.HTMLElement note, String icon, String words) => _fill(note, '$icon\n$words', () {
  add(note, 'glyph $icon');
  add(note, 'quiet type-heading', words);
});

/// The same with a button for what OK does about it: MessagePanel in the client.
void _offer(web.HTMLElement note, String words, String action) => _fill(note, '$words\n$action', () {
  add(note, 'type-heading', words);
  add(note, 'button', action);
});

/// Why nothing came, and a button to try again: ListFailure in the client.
void _sign(web.HTMLElement note, Object failure) => _fill(note, '!\n${problem(failure)}', () {
  add(note, 'glyph error');
  add(note, 'type-heading', problem(failure));
  add(note, 'button', t('try_again'));
});

/// What the remote is on while there is only [note].
web.HTMLElement _lit(web.HTMLElement note) => note.querySelector('.button') as web.HTMLElement? ?? note;
