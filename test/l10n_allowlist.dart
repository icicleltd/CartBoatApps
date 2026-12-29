/// English text that is deliberately NOT translated: proper nouns, type specimens
/// and other strings that read the same in every language. The lint in
/// `l10n_lint_test.dart` fails on any other literal `Text('...')` in lib/features.
const Set<String> kUntranslatedAllowlist = {
  // phone-number format example (checkout)
  '+8801XXXXXXXXX',
};

/// Files that hold English *data tables* which are translated at render time with
/// `context.trText(...)`; `strings_test.dart` asserts every entry has Bangla text.
const Set<String> kTranslatedAtRenderFiles = {'lib/features/home/widgets/promo_carousel.dart'};

/// English strings whose Bangla text legitimately has no Bangla letters
/// (identical in both languages: URLs, quoted placeholders, codes).
const Set<String> kSameInBangla = {'"{term}"', 'SKU  {sku}', 'https://facebook.com/…'};

/// Literals that look like English prose to `l10n_prose_lint_test.dart` but are not
/// user-visible text: font family names, the brand, comparison constants against
/// server wording, regular expressions, HTTP headers and colour/brand-sheet names.
const Set<String> kProseAllowlist = {
  // server model name on a notification (relatedModel), never shown
  'Inquiry',
  // the server replaces a moderated chat message's text with this marker; the app compares
  // against it and shows the translated 's.chat.removed' instead
  '[message removed]',
  // the typed confirmation word for account deletion (kept identical in both languages so it
  // is easy to type) and the website's delete-account page that sits next to it
  'DELETE',
  r'${Env.webBaseUrl}/delete-account',
  // fonts
  'PlusJakartaSans',
  'PhosphorDuotone',
  'Noto Sans Bengali',
  'Hind Siliguri',
  'Siyam Rupali',
  // brand name (never translated) and the wordmark halves
  'CartBoat',
  'Cart',
  'Boat',
  // date formats (intl patterns)
  'd MMM yyyy',
  'd MMM yyyy, h:mm a',
  'h:mm a',
  // comparison / matching constants against server wording (never shown)
  'Validation failed',
  'assess token',
  'access token is expired',
  'invalid access token',
  'invalid credentials',
  'route ',
  'not found',
  'refresh unavailable',
  'verify your account',
  'profile not found',
  'Unrecognized key',
  '"variants"',
  'own review',
  'midnight green',
  'space gray',
  // HTTP headers
  'Accept',
  'Authorization',
  // diagnostic log format (developer-facing)
  r'[error:$source] $message',
  'prefsProvider must be overridden at startup',
  // push setup logs (debug console only)
  r'[Push] could not register this phone: $e',
  r'[Push] Firebase is not set up: $e',
  // regexes and route patterns
  r'^[A-Za-z0-9]{6,12}$',
  r'^https?://[^/]+/api/v1/payments/sslcommerz/result/(success|fail|cancel)(?:[/?#]|$)',
  r'${room.substring(0, i)}:join',
  r'${Paths.track}/:token',
  r'${Paths.legal}/:kind',
  // brand sheet (About): colour names and hex values are proper names
  'Tide',
  'Sail',
  'Seafoam',
  'Ink',
  'Sand',
};
