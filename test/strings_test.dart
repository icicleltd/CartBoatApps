import 'package:cartboat/core/l10n/strings.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/features/auth/login_screen.dart';
import 'package:cartboat/state/preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool hasBangla(String s) => RegExp(r'[ঀ-৿]').hasMatch(s);

void main() {
  test('every string has a non-empty English and Bangla version', () {
    for (final e in kStrings.entries) {
      expect(e.value.length, AppLang.values.length, reason: '${e.key}: one entry per language');
      for (final v in e.value) {
        expect(v.trim(), isNotEmpty, reason: '${e.key} has an empty translation');
      }
      expect(hasBangla(e.value[AppLang.bn.index]), isTrue, reason: '${e.key}: Bangla text is not Bangla');
      expect(hasBangla(e.value[AppLang.en.index]), isFalse, reason: '${e.key}: English text contains Bangla');
    }
  });

  test('lookup falls back to English, then to the key', () {
    expect(const Strings(AppLang.bn).t('login.button'), 'সাইন ইন');
    expect(const Strings(AppLang.en).t('login.button'), 'Sign in');
    expect(const Strings(AppLang.bn).t('no.such.key'), 'no.such.key');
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
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
