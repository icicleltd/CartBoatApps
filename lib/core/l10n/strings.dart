import 'package:flutter/widgets.dart';

import '../utils/formatters.dart';
import 'strings_features.dart';
import 'strings_gaps.dart';
import 'strings_m_home.dart';
import 'strings_m_more.dart';
import 'strings_m_tools.dart';
import 'strings_m_orders.dart';
import 'strings_m_pos.dart';
import 'strings_m_shopping.dart';
import 'strings_report.dart';
import 'strings_m_stock.dart';
import 'strings_more.dart';

/// Languages the app can show. English is the default and the fallback.
enum AppLang {
  en('English'),
  bn('বাংলা');

  const AppLang(this.label);

  /// Shown in the language picker, always in its own script.
  final String label;

  static AppLang fromName(String? name) => AppLang.values.firstWhere((l) => l.name == name, orElse: () => AppLang.en);
}

/// key → [English, Bangla].
///
/// A deliberately small layer: the most visible strings of onboarding, sign-in,
/// cart, checkout, orders and account. Anything not listed here (and any key
/// missing a translation) falls back to English, so a screen is never blank.
/// `test/strings_test.dart` fails if an entry has an empty or missing language.
const Map<String, List<String>> kStrings = {
  // ── onboarding
  'onb.skip': ['Skip', 'এড়িয়ে যান'],
  'onb.next': ['Next', 'পরবর্তী'],
  'onb.start': ['Get started', 'শুরু করুন'],
  'onb.s1.title': ['Every shop,\none cart', 'সব দোকান,\nএকটি কার্ট'],
  'onb.s1.body': [
    'Browse products from many independent sellers and check out once. We split the order per shop for you.',
    'অনেক স্বাধীন বিক্রেতার পণ্য দেখুন এবং একবারেই চেকআউট করুন। অর্ডারটি আমরা দোকান অনুযায়ী ভাগ করে দিই।',
  ],
  'onb.s2.title': ['Deals that\nset sail daily', 'প্রতিদিন নতুন\nঅফারের জোয়ার'],
  'onb.s2.body': [
    'Flash sales, top deals and pre-owned picks, refreshed every day so there is always something new on board.',
    'ফ্ল্যাশ সেল, সেরা অফার ও ব্যবহৃত পণ্য — প্রতিদিন নতুন করে সাজানো, তাই নতুন কিছু সবসময় থাকে।',
  ],
  'onb.s3.title': ['Pay your way,\ntrack every order', 'নিজের পছন্দে পেমেন্ট,\nপ্রতিটি অর্ডার ট্র্যাক'],
  'onb.s3.body': [
    'Cash on delivery, mobile banking or card. Follow each shipment from the shop to your doorstep.',
    'ক্যাশ অন ডেলিভারি, মোবাইল ব্যাংকিং বা কার্ড। দোকান থেকে আপনার দরজা পর্যন্ত প্রতিটি শিপমেন্ট অনুসরণ করুন।',
  ],

  // ── sign in / sign up
  'login.title': ['Welcome back', 'আবার স্বাগতম'],
  'login.subtitle': [
    'Sign in to track orders, sync your details and check out faster.',
    'অর্ডার ট্র্যাক করতে, তথ্য সংরক্ষণ করতে ও দ্রুত চেকআউট করতে সাইন ইন করুন।',
  ],
  'login.button': ['Sign in', 'সাইন ইন'],
  'login.new': ['New to CartBoat? ', 'CartBoat-এ নতুন? '],
  'login.create': ['Create an account', 'অ্যাকাউন্ট খুলুন'],
  'field.identifier': ['Phone number or email', 'ফোন নম্বর বা ইমেইল'],
  'field.password': ['Password', 'পাসওয়ার্ড'],
  'register.title': ['Create your account', 'আপনার অ্যাকাউন্ট খুলুন'],
  'register.tab.customer': ['Customer', 'ক্রেতা'],
  'register.tab.merchant': ['Merchant', 'মার্চেন্ট'],
  'register.merchantSub': ['Open your shop and sell on CartBoat. Setup takes a few minutes.', 'দোকান খুলে CartBoat-এ বিক্রি করুন। কয়েক মিনিটেই হয়ে যায়।'],
  'register.button': ['Send verification code', 'ভেরিফিকেশন কোড পাঠান'],
  'register.have': ['Already have an account? ', 'আগে থেকেই অ্যাকাউন্ট আছে? '],
  'verify.button': ['Verify account', 'অ্যাকাউন্ট ভেরিফাই করুন'],
  'verify.resend': ['Resend code', 'কোড আবার পাঠান'],
  'legal.agree': [
    'I agree to CartBoat\'s Terms of Service and Privacy Policy.',
    'আমি CartBoat-এর সেবার শর্তাবলি ও গোপনীয়তা নীতিতে সম্মত।',
  ],
  'legal.terms': ['Terms of Service', 'সেবার শর্তাবলি'],
  'legal.privacy': ['Privacy Policy', 'গোপনীয়তা নীতি'],

  // ── cart
  'cart.title': ['My cart', 'আমার কার্ট'],
  'cart.clear': ['Clear', 'মুছুন'],
  'cart.empty.title': ['Your cart is empty', 'আপনার কার্ট খালি'],
  'cart.empty.action': ['Start shopping', 'কেনাকাটা শুরু করুন'],
  'cart.total': ['Total', 'মোট'],
  'cart.checkout': ['Checkout', 'চেকআউট'],
  'cart.readd': ['Please remove {name} and add it again', '{name} সরিয়ে আবার যোগ করুন'],
  'pdp.chooseShop': ['Sold by {n} shops', '{n}টি দোকান বিক্রি করছে'],

  // ── checkout
  'checkout.title': ['Checkout', 'চেকআউট'],
  'checkout.place': ['Place order', 'অর্ডার করুন'],
  'checkout.empty.title': ['Nothing to check out', 'চেকআউট করার মতো কিছু নেই'],
  'checkout.empty.message': [
    'Your cart is empty. Add a few things and come back.',
    'আপনার কার্ট খালি। কিছু পণ্য যোগ করে আবার আসুন।',
  ],
  'checkout.empty.action': ['Browse products', 'পণ্য দেখুন'],

  // ── orders
  'orders.title': ['My orders', 'আমার অর্ডার'],
  'orders.all': ['All', 'সব'],
  'orders.signin.title': ['Sign in to see your orders', 'অর্ডার দেখতে সাইন ইন করুন'],

  // ── account
  'acct.shopping': ['Shopping', 'কেনাকাটা'],
  'acct.orders': ['My orders', 'আমার অর্ডার'],
  'acct.saved': ['Saved items', 'সংরক্ষিত পণ্য'],
  'acct.notifications': ['Notifications', 'নোটিফিকেশন'],
  'acct.rewardsHelp': ['Rewards & help', 'রিওয়ার্ড ও সহায়তা'],
  'acct.messages': ['Messages', 'মেসেজ'],
  'acct.support': ['Help & support', 'সহায়তা'],
  'acct.preferences': ['Preferences', 'পছন্দ'],
  'acct.language': ['Language', 'ভাষা'],
  'acct.signout': ['Sign out', 'সাইন আউট'],
};

/// Every table merged: the core table above, the hand-written additions and the
/// per-feature table. Later maps win, but keys are unique across files
/// (`test/strings_test.dart` checks).
final Map<String, List<String>> kAllStrings = {
  ...kStrings,
  ...kStringsMore,
  ...kStringsFeatures,
  ...kStringsGaps,
  ...kStringsMHome,
  ...kStringsMPos,
  ...kStringsMOrders,
  ...kStringsMStock,
  ...kStringsMMore,
  ...kStringsMShopping,
  ...kStringsReport,
  ...kStringsMTools,
};

/// Looks keys up for one language. Missing key/translation → English → the key.
class Strings {
  const Strings(this.lang);
  final AppLang lang;

  /// [args] fill `{name}` placeholders in the translated text, so word order can
  /// differ between languages: `t('cart.items', {'n': 3})`.
  String t(String key, [Map<String, Object?>? args]) {
    final entry = kAllStrings[key];
    if (entry == null) return key;
    final value = entry.length > lang.index ? entry[lang.index] : '';
    final text = value.isEmpty ? entry[0] : value;
    if (args == null || args.isEmpty) return text;
    return text.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => '${args[m.group(1)] ?? ''}');
  }

  static const english = Strings(AppLang.en);

  /// The language the person picked, for code that has no BuildContext (API error copy, models,
  /// repositories). Kept in sync by `LanguageController`; English until it runs.
  static Strings active = Strings.english;

  static Map<String, List<String>>? _byEnglish;

  /// Translates an ENGLISH sentence that lives in a data table (promo banners,
  /// status labels...) where a call to [t] with a key is not possible. Unknown
  /// text comes back unchanged. Backed by the same tables as [t].
  String text(String english) {
    final index = _byEnglish ??= {for (final e in kAllStrings.values) e[0]: e};
    final entry =
        index[english] ??
        (_byLower ??= {for (final e in kAllStrings.values) e[0].toLowerCase(): e})[english.toLowerCase()];
    if (entry == null) return english;
    final value = entry.length > lang.index ? entry[lang.index] : '';
    return value.isEmpty ? english : value;
  }

  static Map<String, List<String>>? _byLower;

  /// Translates a raw API enum value (`cash_on_delivery`, `PAID`, `CUSTOMER`):
  /// title-cased, then looked up case-insensitively. Unknown values stay readable English.
  String value(String raw) => text(titleCase(raw));

  /// "Just now", "5m ago"... in the active language.
  String ago(DateTime d) {
    final diff = DateTime.now().difference(d.toLocal());
    if (diff.inSeconds < 60) return t('time.justNow');
    if (diff.inMinutes < 60) return t('time.minAgo', {'n': diff.inMinutes});
    if (diff.inHours < 24) return t('time.hourAgo', {'n': diff.inHours});
    if (diff.inDays < 7) return t('time.dayAgo', {'n': diff.inDays});
    return shortDate(d);
  }
}

/// Put near the root (see `CartBoatApp`); screens read it through `context.tr`.
class StringsScope extends InheritedWidget {
  const StringsScope({super.key, required this.strings, required super.child});
  final Strings strings;

  static Strings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StringsScope>()?.strings ?? Strings.english;

  @override
  bool updateShouldNotify(StringsScope old) => old.strings.lang != strings.lang;
}

extension TranslateX on BuildContext {
  /// The string for [key] in the user's language. Widgets built without a
  /// [StringsScope] (tests, previews) get English.
  String tr(String key, [Map<String, Object?>? args]) => StringsScope.of(this).t(key, args);

  /// Translates English data-table text, see [Strings.text].
  String trText(String english) => StringsScope.of(this).text(english);

  /// Translates a raw API enum value, see [Strings.value].
  String trValue(String raw) => StringsScope.of(this).value(raw);

  /// Relative time ("5m ago") in the user's language.
  String ago(DateTime d) => StringsScope.of(this).ago(d);
}
