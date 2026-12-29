import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/fold_page.dart';
import '../../components/room.dart';
import '../../components/spinner.dart';
import '../../components/zoom_box.dart';
import '../../constants.dart';
import '../../dev/timing.dart';
import '../../icons.dart';
import '../../theme.dart';
import 'book_image.dart';
import 'book_picture.dart';
import 'page_look.dart';

/// A page of a comic, as far as it has come.
class ComicPicture {
  const ComicPicture({required this.picture, this.closer, this.size, this.problem});

  final BookPicture picture;

  /// With more detail, while someone looks closely.
  final BookPicture? closer;

  /// Null until it has loaded.
  final Size? size;

  /// Why there is nothing to see.
  final String? problem;
}

/// Comics lie on black, whatever somebody chose for pages of text.
final _paints = paintsOf(PageColours.dark);

/// All of one page, or of two beside each other.
class ComicSpread extends StatelessWidget {
  const ComicSpread({super.key, required this.pages, required this.direction, this.zoom, this.isHeld = false});

  /// In the order they are read.
  final List<ComicPicture> pages;
  final TextDirection direction;
  final PictureZoom? zoom;

  /// See [ZoomBox.isHeld].
  final bool isHeld;

  @override
  Widget build(BuildContext context) {
    final hinge = Room.hingeOf(context);
    if (hinge != null && pages.length == 2) {
      final left = direction == TextDirection.ltr ? 0 : 1;
      return FacingPages(spine: hinge, first: _zoom(_page(left)), second: _zoom(_page(1 - left)));
    }
    return FoldPage(
      child: _zoom(
        Row(
          textDirection: direction,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (var index = 0; index < pages.length; index++) Expanded(child: _page(index))],
        ),
      ),
    );
  }

  Widget _zoom(Widget child) => ZoomBox(zoom: zoom, isHeld: isHeld, child: child);

  Widget _page(int index) {
    final page = pages[index];
    return _Loaded(
      page: page,
      // Two pages meet in the middle, as in print, and neither may reach over the other.
      builder: (_) => ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (final picture in [page.picture, ?page.closer])
              BookImage(
                picture: picture,
                paints: _paints,
                isGapless: true,
                alignment: pages.length == 1
                    ? Alignment.center
                    : AlignmentDirectional(index == 0 ? 1 : -1, 0).resolve(direction),
              ),
          ],
        ),
      ),
    );
  }
}

/// One page that is higher than the screen, of which a part is seen.
class ComicStrip extends StatelessWidget {
  const ComicStrip({super.key, required this.page, required this.width, required this.top, this.isHeld = false});

  final ComicPicture page;

  /// How much of the screen it takes, up to 1.
  final double width;

  /// How far down the page, from 0 to 1.
  final double top;

  /// Whether a finger moves it, and it does not glide.
  final bool isHeld;

  @override
  Widget build(BuildContext context) => _Loaded(
    page: page,
    builder: (size) => LayoutBuilder(
      builder: (context, constraints) {
        final shownWidth = constraints.maxWidth * width;
        final height = shownWidth * size.height / size.width;
        final isLong = height > constraints.maxHeight;
        return TweenAnimationBuilder(
          tween: Tween(end: isLong ? top * 2 - 1 : 0.0),
          duration: isHeld ? Duration.zero : scrollDuration,
          curve: Curves.easeOutCubic,
          builder: (context, alignment, picture) => OverflowBox(
            alignment: Alignment(0, alignment),
            minWidth: shownWidth,
            maxWidth: shownWidth,
            minHeight: height,
            maxHeight: height,
            child: picture,
          ),
          child: RepaintBoundary(
            child: BookImage(picture: page.picture, paints: _paints),
          ),
        );
      },
    ),
  );
}

class _Loaded extends StatelessWidget {
  const _Loaded({required this.page, required this.builder});

  final ComicPicture page;
  final Widget Function(Size size) builder;

  @override
  Widget build(BuildContext context) {
    markPicture(context, isThere: page.size != null || page.problem != null);
    return switch (page) {
      ComicPicture(:final Size size) => builder(size),
      ComicPicture(:final String problem) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            const Icon(AppIcons.photo, size: 64, color: Palette.textMuted),
            Text(problem, style: TextStyles.body, textAlign: TextAlign.center),
          ],
        ),
      ),
      _ => const Center(child: Spinner(size: 64)),
    };
  }
}
