part of 'pages.dart';

extension Stories on App {
  /// The whole story of an [item], and everything else the server knows about it, unless only these [facts] count.
  void about(BaseItemDto item, Action back, {List<Fact>? facts}) {
    final page = open(item.isOutside ? 'story outside' : 'story', back);
    final face = add(page.root, 'corner');
    if (session case final session?) avatar(face, session, session.account);
    final text = add(page.root, 'story-text');
    add(text, 'type-title', item.name);
    if (item.type == BaseItemKind.person) {
      final life = describeLife(item, platform.clock.now());
      if (life.isNotEmpty) add(text, 'story-life type-body', life.join('\n'));
    } else if (item.taglines.firstOrNull case final tagline? when tagline.isNotEmpty) {
      add(text, 'story-tagline type-heading', tagline);
    }
    if (item.overview case final overview? when overview.isNotEmpty) add(text, 'story-overview type-body', overview);
    final known = facts ?? (item.type == BaseItemKind.person ? const <Fact>[] : describeAbout(item));
    if (known.isNotEmpty) {
      final list = add(text, 'story-facts');
      for (final (:label, :value) in known) {
        final line = add(list, 'story-fact type-body');
        add(line, 'story-label', label);
        add(line, 'story-value', value);
      }
    }
    var top = 0;
    page.press = (key) {
      if (key == Key.back) return back();
      if (key == Key.up && top == 0) return page.upToMusic();
      final step = switch (key) {
        Key.up => -size('storyStep'),
        Key.down => size('storyStep'),
        _ => 0,
      };
      top = max(0, min(top + step, text.offsetHeight - heightOf('canvas')));
      text.style.transform = 'translateY(-${top}px)';
      face.concealed = top > 0;
    };
  }
}
