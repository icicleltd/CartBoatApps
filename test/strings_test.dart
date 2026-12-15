import 'dart:io';

import 'package:cartboat/core/l10n/strings.dart';
import 'package:cartboat/core/l10n/strings_features.dart';
import 'package:cartboat/core/l10n/strings_gaps.dart';
import 'package:cartboat/core/l10n/strings_m_home.dart';
import 'package:cartboat/core/l10n/strings_m_more.dart';
import 'package:cartboat/core/l10n/strings_m_orders.dart';
import 'package:cartboat/core/l10n/strings_m_pos.dart';
import 'package:cartboat/core/l10n/strings_m_shopping.dart';
import 'package:cartboat/core/l10n/strings_m_stock.dart';
import 'package:cartboat/core/l10n/strings_m_tools.dart';
import 'package:cartboat/core/l10n/strings_report.dart';
import 'package:cartboat/core/l10n/strings_more.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/order.dart';
import 'package:cartboat/data/models/product.dart';
import 'package:cartboat/data/repositories/review_repository.dart';
import 'package:cartboat/features/auth/login_screen.dart';
import 'package:cartboat/features/home/widgets/promo_carousel.dart';
import 'package:cartboat/state/preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n_allowlist.dart';

bool hasBangla(String s) => RegExp(r'[ঀ-৿]').hasMatch(s);
Set<String> placeholders(String s) => RegExp(r'\{(\w+)\}').allMatches(s).map((m) => m.group(1)!).toSet();

void main() {
  test('every key lives in exactly one table', () {
    final total =
        kStrings.length +
        kStringsMore.length +
        kStringsFeatures.length +
        kStringsGaps.length +
        kStringsMHome.length +
        kStringsMPos.length +
        kStringsMOrders.length +
        kStringsMStock.length +
        kStringsMMore.length +
        kStringsMShopping.length +
        kStringsReport.length +
        kStringsMTools.length;
    expect(kAllStrings.length, total, reason: 'a key is defined in two l10n tables');
  });

  test('every string has a non-empty English and Bangla version', () {
    for (final e in kAllStrings.entries) {
      final en = e.value[AppLang.en.index];
      final bn = e.value[AppLang.bn.index];
      expect(e.value.length, AppLang.values.length, reason: '${e.key}: one entry per language');
      expect(en.trim(), isNotEmpty, reason: '${e.key} has an empty English text');
      expect(bn.trim(), isNotEmpty, reason: '${e.key} has an empty Bangla text');
      if (!kSameInBangla.contains(en)) {
        expect(hasBangla(bn), isTrue, reason: '${e.key}: the Bangla text is not Bangla ("$bn")');
        expect(bn, isNot(en), reason: '${e.key}: Bangla is just the English text');
      }
      expect(hasBangla(en), isFalse, reason: '${e.key}: English text contains Bangla');
    }
  });

  test('Bangla never uses a {placeholder} the English text does not have', () {
    // (Bangla may DROP English-only helpers such as a plural {s}.)
    for (final e in kAllStrings.entries) {
      final extra = placeholders(e.value[1]).difference(placeholders(e.value[0]));
      expect(extra, isEmpty, reason: '${e.key}: Bangla has unknown placeholders $extra');
    }
  });

  test('placeholders are filled in both languages', () {
    final withArgs = kAllStrings.entries.firstWhere((e) => placeholders(e.value[0]).isNotEmpty);
    final args = {for (final p in placeholders(withArgs.value[0])) p: 'ARG_$p'};
    for (final lang in AppLang.values) {
      final out = Strings(lang).t(withArgs.key, args);
      expect(out, isNot(contains('{')), reason: '${withArgs.key} (${lang.name}) left a placeholder unfilled');
    }
    expect(const Strings(AppLang.bn).t('forgot.resendIn', {'time': '0:42'}), contains('0:42'));
  });

  test("every context.tr('key') used in lib/ exists", () {
    final used = <String, String>{};
    final call = RegExp(r"\.tr\(\s*'([^']+)'");
    final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
    for (final f in files) {
      for (final m in call.allMatches(f.readAsStringSync())) {
        used.putIfAbsent(m.group(1)!, () => f.path);
      }
    }
    expect(used, isNotEmpty);
    final unknown = used.entries.where((e) => !kAllStrings.containsKey(e.key)).map((e) => '${e.key} (${e.value})');
    expect(unknown, isEmpty, reason: 'keys used in code but missing from the l10n tables');
  });

  test('lookup falls back to English, then to the key', () {
    expect(const Strings(AppLang.bn).t('login.button'), 'সাইন ইন');
    expect(const Strings(AppLang.en).t('login.button'), 'Sign in');
    expect(const Strings(AppLang.bn).t('no.such.key'), 'no.such.key');
    expect(const Strings(AppLang.bn).text('English that is in no table'), 'English that is in no table');
  });

  group('English kept in data tables is translated at render time (trText)', () {
    const bn = Strings(AppLang.bn);
    void translated(String english, String where) {
      expect(bn.text(english), isNot(english), reason: '$where: "$english" has no Bangla text');
      expect(hasBangla(bn.text(english)), isTrue, reason: '$where: "$english"');
    }

    test('promo banners', () {
      for (final p in promos) {
        for (final text in [p.eyebrow, p.title, p.body, p.cta, p.listTitle]) {
          translated(text, 'promo ${p.listTitle}');
        }
      }
    });

    test('order stages, payment options, sorts, tags, review sorts, conditions', () {
      for (final s in OrderStage.values) {
        translated(s.label, 'OrderStage.${s.name}');
      }
      for (final o in PaymentMethodOption.all) {
        translated(o.label, 'payment ${o.value}');
        if (o.value != 'card') translated(o.hint, 'payment hint ${o.value}'); // card hint = brand names
      }
      for (final s in ProductSort.values) {
        translated(s.label, 'ProductSort.${s.name}');
      }
      for (final t in ProductTags.labels.entries) {
        translated(t.value, 'tag ${t.key}');
      }
      for (final r in ReviewSort.values) {
        translated(r.label, 'ReviewSort.${r.name}');
      }
      for (final c in ProductCondition.values) {
        translated(c.label, 'ProductCondition.${c.name}');
      }
    });

    test('shell tabs and appearance options', () {
      for (final t in ['Home', 'Explore', 'Cart', 'Account', 'Auto', 'Light', 'Dark']) {
        translated(t, 'nav / appearance');
      }
    });
  });

  test('the language is remembered', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(container.dispose);
    expect(container.read(languageProvider), AppLang.en);
    container.read(languageProvider.notifier).set(AppLang.bn);
    expect(prefs.getString(PrefKeys.language), 'bn');
    final fresh = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(fresh.dispose);
    expect(fresh.read(languageProvider), AppLang.bn);
  });

  for (final lang in AppLang.values) {
    testWidgets('sign-in screen is shown in ${lang.label}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [prefsProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => StringsScope(strings: Strings(lang), child: child!),
            home: const LoginScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.text(Strings(lang).t('login.title')), findsOneWidget);
      expect(find.text(Strings(lang).t('login.button')), findsWidgets);
      expect(find.text(Strings(lang).t('forgot.link')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
