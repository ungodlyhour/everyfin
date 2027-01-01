part of 'pages.dart';

/// A few words where a list would be, and a button for what OK does about it: MessagePanel in the client.
void _offer(web.HTMLElement note, String words, String action) {
  note.textContent = '';
  add(note, 'type-heading', words);
  add(note, 'button', action);
}

/// Why nothing came, and a button to try again: ListFailure in the client.
void _sign(web.HTMLElement note, Object failure) {
  _offer(note, problem(failure), t('try_again'));
  note.insertBefore(add(note, 'glyph error'), note.firstChild);
}

/// What the remote is on while there is only [note].
web.HTMLElement _lit(web.HTMLElement note) => note.querySelector('.button') as web.HTMLElement? ?? note;
