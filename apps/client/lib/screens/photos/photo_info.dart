import 'package:core/photo_words.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/edges.dart';
import '../../components/highlight_scroll.dart';
import '../../components/load_view.dart';
import '../../components/option_menu.dart';
import '../../input/remote.dart';
import '../../scope.dart';
import '../../theme.dart';

/// Shows what the camera wrote down about a picture, beside it.
Future<void> showPhotoInfo(BuildContext context, BaseItemDto item) => showPanel(
  context,
  title: item.name ?? '',
  builder: (context) => PhotoInfo(item: item, onClose: () => Navigator.of(context).pop()),
);

class PhotoInfo extends StatefulWidget {
  const PhotoInfo({super.key, required this.item, this.onClose});

  final VoidCallback? onClose;

  final BaseItemDto item;

  @override
  State<PhotoInfo> createState() => _PhotoInfoState();
}

class _PhotoInfoState extends State<PhotoInfo> {
  static const _step = 160.0;

  final _scroll = ListScroll();
  final _node = FocusNode();

  @override
  void dispose() {
    _scroll.dispose();
    _node.dispose();
    super.dispose();
  }

  bool _onPress(RemotePress press) {
    switch (press.key) {
      case RemoteKey.select when !press.isRepeat && widget.onClose != null:
        widget.onClose!();
      case RemoteKey.up:
        _move(-_step);
      case RemoteKey.down:
        _move(_step);
      case _:
        return false;
    }
    return true;
  }

  /// There is no list before the photo is here.
  void _move(double by) => _scroll.hasClients ? _scroll.moveBy(by) : null;

  @override
  Widget build(BuildContext context) => RemoteArea(
    canFocus: false,
    onPress: _onPress,
    child: LoadView(
      focusNode: widget.onClose == null ? null : _node,
      load: () => SessionScope.of(context).library.getItem(widget.item.id!),
      builder: (context, photo) => RemoteArea(
        focusNode: _node,
        isAutofocused: widget.onClose != null,
        onPress: (_) => false,
        child: SingleChildScrollView(
          controller: _scroll,
          padding: EdgeInsets.only(bottom: WithinEdges.lowerOf(context)),
          child: _Facts(photo: photo),
        ),
      ),
    ),
  );
}

class _Facts extends StatelessWidget {
  const _Facts({required this.photo});

  final BaseItemDto photo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: [
        for (final (:label, :value) in listPhotoFacts(photo))
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyles.small),
              Text(value, style: TextStyles.label),
            ],
          ),
      ],
    ),
  );
}
