import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'format.dart';
import 'words.dart';

/// The tabs of a library of photos and home videos: what a setting remembers them by, their name, and what they show
/// wherever that lies. Null for the library as it is, folder by folder.
List<({String id, String label, BaseItemKind? kind})> describePhotoTabs() => [
  (id: 'folders', label: t('folders'), kind: null),
  (id: 'photos', label: t('photos'), kind: BaseItemKind.photo),
  (id: 'photoalbums', label: t('albums'), kind: BaseItemKind.photoAlbum),
  (id: 'videos', label: t('videos'), kind: BaseItemKind.video),
];

String describePhotoOrder(PhotoOrder order) => switch (order) {
  PhotoOrder.name => t('photo_order_name'),
  PhotoOrder.oldest => t('photo_order_oldest'),
  PhotoOrder.newest => t('photo_order_newest'),
  PhotoOrder.added => t('photo_order_added'),
};

/// When a picture was taken and what it lies in, for the line below its name.
String describePhoto(BaseItemDto photo) =>
    [if (photo.takenAt case final time?) formatDateTime(time), ?photo.album].join('  ·  ');

/// What the camera wrote down about a picture, and where it lies.
List<({String label, String value})> listPhotoFacts(BaseItemDto photo) => [
  for (final (label, value) in [
    (t('photo_taken'), photo.takenAt == null ? null : formatDateTime(photo.takenAt!)),
    (t('photo_album'), photo.album),
    (t('photo_camera'), photo.camera),
    (t('photo_exposure'), photo.exposure),
    (t('photo_size'), photo.pictureSize),
    (t('photo_place'), photo.place),
    (t('photo_tags'), photo.tags.isEmpty ? null : photo.tags.join(', ')),
    (t('photo_software'), photo.software),
    (t('photo_file'), photo.path?.split(RegExp(r'[/\\]')).last),
    (t('photo_note'), photo.overview),
  ])
    if (value != null && value.trim().isNotEmpty) (label: label, value: value),
];
