import 'core.dart';

const fallbackLanguage = 'en';

/// How texts, dates and times are written for whoever is in front of the TV.
typedef Reading = ({
  LanguageTag language,

  /// The same with the country the TV is in, as far as anyone knows it.
  LanguageTag local,
  Map<String, String> texts,
  bool is24Hour,
  DateOrder dates,
});

final reading = Observable<Reading>((
  language: const LanguageTag(language: fallbackLanguage),
  local: const LanguageTag(language: fallbackLanguage),
  texts: const {},
  is24Hour: true,
  dates: DateOrder.dayFirst,
));

Map<String, String> english = const {};

/// The text for a key, with `{name}` replaced by the value called `name`. What has not been
/// translated yet is shown in English.
String t(String key, [Map<String, Object> values = const {}]) =>
    _fill(reading.value.texts[key] ?? english[key] ?? key, values);

/// The text for a number of things. English needs `key_one` and `key_other`, other languages may
/// need more. The number itself is `{count}`.
String plural(String key, int count, [Map<String, Object> more = const {}]) {
  final values = {...more, 'count': formatNumber(count)};
  for (final (language, texts) in [
    (reading.value.language.language, reading.value.texts),
    (fallbackLanguage, english),
  ]) {
    final text = texts['${key}_${pluralForm(language, count).name}'] ?? texts['${key}_${PluralForm.other.name}'];
    if (text != null) {
      return _fill(text, values);
    }
  }
  return key;
}

/// `12,345.6` the way the language writes it.
String formatNumber(num value, {int decimals = 0}) {
  final [whole, ...fraction] = value.toStringAsFixed(decimals).split('.');
  final grouped = whole.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => t('thousands_separator'));
  return [grouped, ...fraction].join(t('decimal_separator'));
}

String _fill(String text, Map<String, Object> values) =>
    values.entries.fold(text, (text, value) => text.replaceAll('{${value.key}}', '${value.value}'));
