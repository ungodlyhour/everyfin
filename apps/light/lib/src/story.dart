part of 'pages.dart';

extension Stories on App {
  /// The whole story of an [item], and everything else the server knows about it, unless only these [facts] count. Lies
  /// [over] another page, or else leads [back].
  void about(BaseItemDto item, Action back, {List<Fact>? facts, Page? over}) => _tellOn(
    over == null ? open('story ${item.isOutside ? 'outside' : ''}', back) : _overlay(over, 'story covering'),
    item.name ?? '',
    (text) {
      if (item.type == BaseItemKind.person) {
        final life = describeLife(item, platform.clock.now());
        if (life.isNotEmpty) add(text, 'story-life type-body', life.join('\n'));
      } else if (item.taglines.firstOrNull case final tagline? when tagline.isNotEmpty) {
        add(text, 'story-tagline type-heading', tagline);
      }
      if (item.overview case final overview? when overview.isNotEmpty) add(text, 'story-overview type-body', overview);
      final known = facts ?? (item.type == BaseItemKind.person ? const <Fact>[] : describeAbout(item));
      if (known.isNotEmpty) _addFacts(text, known);
    },
    resume: () => about(item, back, facts: facts),
  );

  void _addFacts(web.Element parent, List<Fact> facts) {
    final list = add(parent, 'story-facts');
    for (final (:label, :value) in facts) {
      final line = add(list, 'story-fact type-body');
      add(line, 'story-label', label);
      add(line, 'story-value', value);
    }
  }

  /// More text than fits on the screen, moved with Up and Down: ReadingPage in the client.
  void _story(String title, Action back, void Function(web.HTMLElement text) write) =>
      _tellOn(open('story', back), title, write, resume: () => _story(title, back, write));

  void _tellOn(Page page, String title, void Function(web.HTMLElement text) write, {required Action resume}) {
    page.resume = resume;
    final face = _corner(page, session!);
    final text = add(page.root, 'story-text');
    add(text, 'type-title', title);
    write(text);
    var top = 0;
    page.press = (key) {
      if (key == Key.back) return page.back();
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
