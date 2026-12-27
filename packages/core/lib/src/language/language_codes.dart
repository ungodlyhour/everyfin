/// The short code of a language for its codes of three letters. Some have two of those, and files use either.
const _short = {
  ...{'afr': 'af', 'alb': 'sq', 'sqi': 'sq', 'ara': 'ar', 'arm': 'hy', 'hye': 'hy', 'aze': 'az', 'baq': 'eu'},
  ...{'eus': 'eu', 'bel': 'be', 'ben': 'bn', 'bos': 'bs', 'bul': 'bg', 'bur': 'my', 'mya': 'my', 'cat': 'ca'},
  ...{'chi': 'zh', 'zho': 'zh', 'cze': 'cs', 'ces': 'cs', 'dan': 'da', 'dut': 'nl', 'nld': 'nl', 'eng': 'en'},
  ...{'est': 'et', 'fil': 'fil', 'fin': 'fi', 'fre': 'fr', 'fra': 'fr', 'geo': 'ka', 'kat': 'ka', 'ger': 'de'},
  ...{'deu': 'de', 'gle': 'ga', 'glg': 'gl', 'gre': 'el', 'ell': 'el', 'heb': 'he', 'hin': 'hi', 'hrv': 'hr'},
  ...{'hun': 'hu', 'ice': 'is', 'isl': 'is', 'ind': 'id', 'ita': 'it', 'jpn': 'ja', 'kan': 'kn', 'kaz': 'kk'},
  ...{'khm': 'km', 'kor': 'ko', 'lao': 'lo', 'lav': 'lv', 'lit': 'lt', 'mac': 'mk', 'mkd': 'mk', 'mal': 'ml'},
  ...{'mar': 'mr', 'may': 'ms', 'msa': 'ms', 'mon': 'mn', 'nob': 'nb', 'nor': 'nb', 'nno': 'nb', 'per': 'fa'},
  ...{'fas': 'fa', 'pol': 'pl', 'por': 'pt', 'rum': 'ro', 'ron': 'ro', 'rus': 'ru', 'slo': 'sk', 'slk': 'sk'},
  ...{'slv': 'sl', 'spa': 'es', 'srp': 'sr', 'swa': 'sw', 'swe': 'sv', 'tam': 'ta', 'tel': 'te', 'tha': 'th'},
  ...{'tur': 'tr', 'ukr': 'uk', 'urd': 'ur', 'uzb': 'uz', 'vie': 'vi', 'wel': 'cy', 'cym': 'cy', 'zul': 'zu'},
  'no': 'nb',
  'nn': 'nb',
};

/// What a language calls itself, by its short code. Whoever makes a file likes to write that as the title of a track.
const ownLanguageNames = {
  ...{'ar': 'العربية', 'bg': 'Български', 'ca': 'Català', 'cs': 'Čeština', 'da': 'Dansk', 'de': 'Deutsch'},
  ...{'el': 'Ελληνικά', 'en': 'English', 'es': 'Español', 'et': 'Eesti', 'fa': 'فارسی', 'fi': 'Suomi'},
  ...{'fr': 'Français', 'he': 'עברית', 'hi': 'हिन्दी', 'hr': 'Hrvatski', 'hu': 'Magyar', 'id': 'Bahasa Indonesia'},
  ...{'is': 'Íslenska', 'it': 'Italiano', 'ja': '日本語', 'ko': '한국어', 'lt': 'Lietuvių', 'lv': 'Latviešu'},
  ...{'ms': 'Bahasa Melayu', 'nb': 'Norsk', 'nl': 'Nederlands', 'pl': 'Polski', 'pt': 'Português', 'ro': 'Română'},
  ...{'ru': 'Русский', 'sk': 'Slovenčina', 'sl': 'Slovenščina', 'sr': 'Српски', 'sv': 'Svenska', 'th': 'ไทย'},
  ...{'tr': 'Türkçe', 'uk': 'Українська', 'vi': 'Tiếng Việt', 'zh': '中文'},
};

/// What files write when they do not know.
const _unknown = {'', 'und', 'unk', 'mis', 'zxx'};

/// The server's own name for the language a film was made in.
const originalLanguage = 'OriginalLanguage';

final _joint = RegExp('[-_]');

/// One and the same code for a language, however a file, a server or a TV writes it: `ger`, `deu` and `de-AT` are all
/// `de`. Null for one that nobody knows.
String? shortLanguage(String? code) {
  final language = code?.toLowerCase().split(_joint).first ?? '';
  return _unknown.contains(language) ? null : _short[language] ?? language;
}
