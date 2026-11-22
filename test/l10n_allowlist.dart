/// English text that is deliberately NOT translated: proper nouns, type specimens
/// and other strings that read the same in every language. The lint in
/// `l10n_lint_test.dart` fails on any other literal `Text('...')` in lib/features.
const Set<String> kUntranslatedAllowlist = {
  // brand sheet (About screen): the typeface name and its specimen line
  'Plus Jakarta Sans',
  'Aa Bb Cc 0123456789',
  // phone-number format example (checkout)
  '+8801XXXXXXXXX',
};

/// Files that hold English *data tables* which are translated at render time with
/// `context.trText(...)`; `strings_test.dart` asserts every entry has Bangla text.
const Set<String> kTranslatedAtRenderFiles = {'lib/features/home/widgets/promo_carousel.dart'};

/// English strings whose Bangla text legitimately has no Bangla letters
/// (identical in both languages: URLs, quoted placeholders, codes).
const Set<String> kSameInBangla = {'"{term}"', 'SKU  {sku}', 'https://facebook.com/…'};
