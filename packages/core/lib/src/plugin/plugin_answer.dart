import 'dart:math';

/// Something that the plugin can do, by the name that it has there.
class PluginFeature {
  const PluginFeature(this.name, {this.versions = const {1}});

  static const debug = PluginFeature('debug');
  static const subtitles = PluginFeature('subtitles');
  static const downloads = PluginFeature('downloads');
  static const requests = PluginFeature('requests');
  static const limits = PluginFeature('limits');
  static const care = PluginFeature('care');
  static const simple = PluginFeature('simple');
  static const picks = PluginFeature('picks');
  static const watching = PluginFeature('watching');

  final String name;

  /// Those that this app can talk to.
  final Set<int> versions;
}

/// A feature that is there for somebody: in the newest version that both sides know, and with all that it says.
typedef FeatureOffer = ({int version, Map<String, Object?> values});

/// What the plugin can do for whoever has asked it, as docs/plugin.md describes it.
class PluginAnswer {
  const PluginAnswer._(this.json, {required this.version, required Map<String, Object?> features})
    : _features = features;

  /// Null for anything that the plugin would not say.
  static PluginAnswer? read(Object? json) => switch (json) {
    final Map<String, Object?> json &&
        {'plugin': final String version, 'features': final Map<String, Object?> features} =>
      PluginAnswer._(json, version: version, features: features),
    _ => null,
  };

  final Map<String, Object?> json;
  final String version;
  final Map<String, Object?> _features;

  /// Whether both sides know how to use it, even if it is currently switched off.
  bool supports(PluginFeature feature) => switch (_features[feature.name]) {
    {'v': final List<Object?> versions} => versions.whereType<int>().any(feature.versions.contains),
    _ => false,
  };

  /// Null for a feature that the plugin does not have.
  bool? isOn(PluginFeature feature) => switch (_features[feature.name]) {
    {'on': final bool isOn} => isOn,
    _ => null,
  };

  /// Whether the plugin has no such feature or explicitly switched it off for this person.
  bool lacks(PluginFeature feature) => !_features.containsKey(feature.name) || isOn(feature) == false;

  /// How a feature stands for this person in its own word, also while it is not there for them. Null where it has none.
  String? stateOf(PluginFeature feature) => switch (_features[feature.name]) {
    {'state': final String state} => state,
    _ => null,
  };

  /// For how many people an administrator has turned it on. Null where that is for everybody, and for whoever is none.
  int? countOf(PluginFeature feature) => switch (_features[feature.name]) {
    {'people': final int people} => people,
    _ => null,
  };

  /// Null for a feature that is not there for this person, or only in versions that this app does not know.
  FeatureOffer? offer(PluginFeature feature) {
    if (_features[feature.name]
        case final Map<String, Object?> values && {'on': true, 'v': final List<Object?> versions}) {
      final known = versions.whereType<int>().where(feature.versions.contains);
      return known.isEmpty ? null : (version: known.reduce(max), values: values);
    }

    return null;
  }
}
