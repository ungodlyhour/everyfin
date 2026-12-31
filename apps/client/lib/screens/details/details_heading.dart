import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:core/request_words.dart';
import 'package:core/title_words.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/artwork_image.dart';
import '../../components/backdrop.dart';
import '../../components/detail_text.dart';
import '../../components/facts_line.dart';
import '../../components/file_badges.dart';
import '../../components/markable.dart';
import '../../components/observe.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/server_picture.dart';
import '../../components/spoken_heading.dart';
import '../../components/whole_words.dart';
import '../../file_words.dart';
import '../../scope.dart';
import '../../theme.dart';
import 'about_page.dart';
import 'story.dart';
import 'under_sky.dart';

export 'package:core/title_words.dart' show describeFacts;

/// What an item is: its name, the facts worth knowing first, and the start of its story. Select shows the rest.
///
/// On a TV every line keeps its room, also while there is nothing to say in it. So the name stands where it does from the
/// start, whatever the server adds to what a card knows. Where there is less room it is as high as what it says, and the
/// name stands still as well, see [UnderSky].
class DetailsHeading extends StatefulWidget {
  const DetailsHeading({
    super.key,
    required this.item,
    this.version,
    this.badges = const [],
    this.isWaiting = false,
    this.keepsTagline = false,
    required this.focusNode,
  });

  /// On a page with as much room as a TV has.
  static double heightOf(BuildContext context) => 372 * RoomText.growthOf(context);

  final BaseItemDto item;

  /// The version whose length and picture quality count. The item itself, unless told otherwise.
  final BaseItemDto? version;

  /// What the file of that is. It has its place where there is to be a file, also while nobody knows more of it.
  final List<FileBadge> badges;

  /// Whether [item] is only what a card knows.
  final bool isWaiting;

  /// Whether the tagline has room even if there is none, for when nobody knew that when the page was opened.
  final bool keepsTagline;
  final FocusNode focusNode;

  @override
  State<DetailsHeading> createState() => _DetailsHeadingState();
}

class _DetailsHeadingState extends State<DetailsHeading> {
  static const _smallLine = 22.0;

  /// Longer names than this are written smaller, so they still fit.
  static const _longName = 44;
  static const _logo = Size(400, 110);

  /// On a narrow page. That is enough for all but the strangest, also with large texts.
  static const _mostNameLines = 9;

  late final DateTime Function() _now = ServicesScope.of(context).now;
  late final Timer _minute;

  BaseItemDto get _item => widget.item;

  @override
  void initState() {
    super.initState();
    // For the time a film ends.
    _minute = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _minute.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Observe(
    SessionScope.of(context).preferences.hasFileBadges,
    builder: (context, isOn) {
      final hasBadges = isOn && _item.hasFile;
      return SpokenHeading(
        child: Room.of(context).isAmple
            ? _buildWhole(hasBadges: hasBadges)
            : _buildFlowing(hasBadges: hasBadges && (widget.isWaiting || widget.badges.isNotEmpty)),
      );
    },
  );

  /// As high as [DetailsHeading.heightOf].
  Widget _buildWhole({required bool hasBadges}) {
    final smallLine = _smallLine * RoomText.growthOf(context);
    final lines = [
      _title(),
      if (_item.type == BaseItemKind.episode) Text(_item.name ?? '', style: TextStyles.heading, maxLines: 1),
      if (_item.type == BaseItemKind.musicVideo && _item.artists.isNotEmpty)
        Text(_item.artists.join(', '), style: TextStyles.heading, maxLines: 1),
      if (_item.wholeName case final String whole) Text(whole, style: TextStyles.heading, maxLines: 1),
      if (_item.taglines.firstOrNull ?? '' case final tagline when tagline.isNotEmpty || widget.keepsTagline)
        Text(tagline, style: TextStyles.body.copyWith(fontStyle: FontStyle.italic), maxLines: 1),
      SizedBox(
        height: smallLine,
        child: FactsLine(
          facts: describeFacts(
            _item,
            version: widget.version,
            now: _now(),
            isWaiting: widget.isWaiting,
            hasPicture: !hasBadges,
          ),
        ),
      ),
      if (hasBadges) FileBadges(widget.badges),
      SizedBox(
        height: smallLine,
        child: Text(_credits, style: TextStyles.small.copyWith(fontSize: 16), maxLines: 1),
      ),
    ];
    final lineCount = lines.length > (hasBadges ? 5 : 4) ? 2 : 3;
    return SizedBox(
      height: DetailsHeading.heightOf(context),
      child: Padding(
        padding: Room.marginsOf(context, inset: Story.inset).copyWith(bottom: 12),
        child: SizedBox(
          width: Sizes.widestText,
          child: DefaultTextStyle.merge(
            overflow: TextOverflow.ellipsis,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _inInset(
                  Markable(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [for (final line in lines) MarkableLine(child: line)],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                // Below a name of three lines there is less room.
                Flexible(
                  child: LayoutBuilder(
                    builder: (context, room) {
                      final fitting = min(lineCount, Story.linesIn(context, room.maxHeight));
                      return SizedBox(
                        height: Story.heightFor(context, fitting),
                        child: Align(
                          alignment: AlignmentDirectional.topStart,
                          child: _hasStory
                              ? Story(
                                  text: _story,
                                  lineCount: fitting,
                                  focusNode: widget.focusNode,
                                  onSelect: () => openAbout(context, _item),
                                )
                              : null,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// As high as its lines are. Large ones make way for the button below them, and are told with the rest of the story.
  Widget _buildFlowing({required bool hasBadges}) {
    final room = Room.of(context);
    final isLarge = RoomText.isLarge(context);
    final facts = describeFacts(
      _item,
      version: widget.version,
      now: _now(),
      isWaiting: widget.isWaiting,
      hasRatings: !isLarge,
      hasEnd: !room.isNarrow,
      hasPicture: !hasBadges,
    );
    final tagline = _item.taglines.firstOrNull ?? '';
    final about = [
      for (final line in [
        if (_item.type == BaseItemKind.episode) ?_item.name,
        if (_item.type == BaseItemKind.musicVideo) _item.artists.join(', '),
        ?_item.wholeName,
      ])
        if (line.isNotEmpty) Text(line, style: TextStyles.heading, maxLines: 3),
      if (!room.isLow && !isLarge && (tagline.isNotEmpty || widget.isWaiting && widget.keepsTagline))
        Text(tagline, style: TextStyles.body.copyWith(fontStyle: FontStyle.italic), maxLines: 3),
      if (facts.isNotEmpty) FactsLine(facts: facts, isWrapping: true),
      if (hasBadges)
        // On a narrow page there is always more of a video than fits into one row.
        FileBadges(widget.badges, rows: room.isNarrow && !isLarge && !_item.isHeard ? 2 : 1),
      if (_credits.isNotEmpty && !isLarge)
        DetailText(_credits, style: TextStyles.small.copyWith(fontSize: 16), maxLines: 3),
    ];
    return Padding(
      padding: Room.marginsOf(context, inset: Story.inset).copyWith(bottom: 8),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        heightFactor: 1,
        child: SizedBox(
          width: Sizes.widestText,
          child: DefaultTextStyle.merge(
            overflow: TextOverflow.ellipsis,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                _inInset(
                  Markable(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        UnderSky(
                          child: Padding(
                            // Beside who is watching, where that has no line of its own above this.
                            padding: EdgeInsetsDirectional.only(end: room.hasColumn ? Sizes.corner : 0),
                            child: MarkableLine(child: _title()),
                          ),
                        ),
                        for (final line in about) MarkableLine(child: line),
                      ],
                    ),
                  ),
                ),
                if (_hasStory)
                  Story(
                    text: _story,
                    lineCount: isLarge ? 1 : (room.isLow || _item.type == BaseItemKind.series ? 2 : 3),
                    focusNode: widget.focusNode,
                    onSelect: () => openAbout(context, _item),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _inInset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Story.inset),
    child: child,
  );

  String? get _story {
    final reason = describeSuggestion(SessionScope.of(context).mixed.reasonOf(_item));
    return reason == null ? _item.overview : [reason, ?_item.overview].join(' ');
  }

  /// A card may not know yet that there is one.
  bool get _hasStory => (_story?.isNotEmpty ?? false) || !widget.isWaiting && hasAbout(_item);

  /// Genres and who made it, in one line.
  String get _credits => describeCredits(_item);

  Widget _title() {
    final artwork = _item.logo;
    final text = _titleText();
    // As much smaller than on a TV as the name would be.
    final scale = MediaQuery.textScalerOf(context).scale(TextStyles.display.fontSize!) / TextStyles.display.fontSize!;
    return artwork == null
        ? text
        : Semantics(
            label: _name,
            // A picture is a stop of its own, and would be said after the lines below it.
            excludeSemantics: true,
            child: SizedBox.fromSize(
              size: _logo * scale,
              child: ServerPicture(
                image: artworkProvider(context, artwork, _logo.width * scale),
                fit: BoxFit.contain,
                alignment: AlignmentDirectional.bottomStart,
                fallback: text,
              ),
            ),
          );
  }

  String get _name => (_item.type == BaseItemKind.episode ? _item.seriesName : null) ?? _item.name ?? '';

  Widget _titleText() {
    final style = _name.length > _longName ? TextStyles.display.copyWith(fontSize: 34) : TextStyles.display;
    return Room.of(context).isNarrow
        ? ShadedName(
            child: WholeWords(_name, style: style, maxLines: _mostNameLines),
          )
        : ConstrainedBox(
            constraints: BoxConstraints(maxWidth: Backdrop.wordsWidthOf(context)),
            child: Text(_name, style: style, maxLines: 3),
          );
  }
}
