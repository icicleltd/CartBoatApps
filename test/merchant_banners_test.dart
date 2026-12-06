import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cartboat/core/l10n/strings.dart';
import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/merchant.dart';
import 'package:cartboat/data/repositories/shop_banner_repository.dart';
import 'package:cartboat/data/repositories/upload_repository.dart';
import 'package:cartboat/features/merchant/more/banner_manager.dart';
import 'package:cartboat/shared/widgets/common.dart' show PrimaryButton;
import 'package:cartboat/state/merchant_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/merchant/$name.json').readAsStringSync()) as Map<String, dynamic>;

/// What `GET /seller/my-company` returned after three banners were saved
/// (the second one was saved without a title, so the server holds the shop name).
List<ShopBanner> _serverBanners() => [
  for (final j in ((_fixture('my_company_banners')['data'] as Map)['banner'] as List)) ShopBanner.fromJson(j as Map<String, dynamic>),
];

class _FakeBanners implements ShopBannerRepository {
  _FakeBanners(this.initial, {this.fail = false});
  final List<ShopBanner> initial;
  final bool fail;
  final saved = <({List<ShopBanner> banners, String untitled})>[];

  @override
  Future<List<ShopBanner>> load() async => initial;

  @override
  Future<void> save(List<ShopBanner> banners, {required String untitled}) async {
    if (fail) throw 'The server said no';
    saved.add((banners: banners, untitled: untitled));
  }
}

class _FakePhotos implements PhotoSource {
  @override
  Future<PickedPhoto?> pick({required bool camera}) async => PickedPhoto(bytes: Uint8List.fromList([1, 2, 3]), name: 'p.jpg');
}

class _FakeUpload implements UploadRepository {
  var n = 0;
  final folders = <String>[];
  @override
  Future<String> uploadImage(PickedPhoto photo, {String folder = 'products'}) async {
    folders.add(folder);
    return 'https://api.cartboat.com/uploads/$folder/new${++n}.webp';
  }
}

late _FakeBanners _repo;
late _FakeUpload _upload;
var _shopReads = 0;

Future<void> _pump(WidgetTester tester, {double scale = 1, List<String>? errors, List<ShopBanner>? banners, bool fail = false}) async {
  _repo = _FakeBanners(banners ?? _serverBanners(), fail: fail);
  _upload = _FakeUpload();
  _shopReads = 0;
  tester.view.physicalSize = const Size(1080, 9000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final previous = FlutterError.onError;
  if (errors != null) FlutterError.onError = (d) => errors.add(d.toString().split('\n').take(14).join('\n'));
  final shop = MerchantShop.fromJson((_fixture('my_company')['data']) as Map<String, dynamic>);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        shopBannerRepositoryProvider.overrideWithValue(_repo),
        photoSourceProvider.overrideWithValue(_FakePhotos()),
        uploadRepositoryProvider.overrideWithValue(_upload),
        myShopProvider.overrideWith((ref) async {
          _shopReads++;
          return shop;
        }),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => StringsScope(
          strings: Strings(AppLang.en),
          child: MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        ),
        home: const Scaffold(body: SingleChildScrollView(padding: EdgeInsets.all(16), child: BannerManager())),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
  FlutterError.onError = previous; // restored at the END of the helper
}

class _Adapter implements HttpClientAdapter {
  final bodies = <Map<String, dynamic>>[];
  final paths = <String>[];
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    paths.add('${options.method} ${options.path}');
    if (options.data is Map) bodies.add(Map<String, dynamic>.from(options.data as Map));
    final body = options.method == 'GET' ? _fixture('my_company_banners') : _fixture('banner_update');
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

List<String> _titles(WidgetTester tester) => [for (final f in tester.widgetList<TextField>(find.byType(TextField))) f.controller!.text];

void main() {
  group('banner repository (real server JSON)', () {
    test('loads the banners in the order the server numbers them', () async {
      final repo = ShopBannerRepository(ApiClient(Dio()..httpClientAdapter = _Adapter()));
      final banners = await repo.load();
      expect(banners.map((b) => b.title), ['Eid sale', 'Blue Door Boutique', 'New arrivals']);
      expect(banners.first.image, startsWith('https://'));
    });

    test('saves the whole list, numbered 1..n, and fills the title the server insists on', () async {
      final adapter = _Adapter();
      final repo = ShopBannerRepository(ApiClient(Dio()..httpClientAdapter = adapter));
      await repo.save(
        const [
          ShopBanner(image: 'https://x.test/a.webp', title: '  Eid  '),
          ShopBanner(image: 'https://x.test/b.webp', description: 'kept'),
        ],
        untitled: 'Blue Door Boutique',
      );
      expect(adapter.paths.single, 'PATCH /seller/update-profile');
      final banners = adapter.bodies.single['banner'] as List;
      expect(banners, [
        {'title': 'Eid', 'description': '', 'image': 'https://x.test/a.webp', 'orderNumber': 1},
        {'title': 'Blue Door Boutique', 'description': 'kept', 'image': 'https://x.test/b.webp', 'orderNumber': 2},
      ]);
      expect(adapter.bodies.single.keys, ['banner']); // nothing else of the profile is touched
    });

    test('the server answer shapes are the ones captured from the real backend', () {
      expect(_fixture('banner_update')['status'], 200);
      expect(_fixture('banner_update_error')['status'], 400);
      expect(jsonEncode(_fixture('banner_update_error')), contains('maximum 5 banners'));
    });
  });

  group('banner manager', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('shows what the shop has, and saving is only possible after a change (${scale}x)', (tester) async {
        final errors = <String>[];
        await _pump(tester, scale: scale, errors: errors);
        expect(find.text('Shop banners'), findsOneWidget);
        expect(_titles(tester), ['Eid sale', '', 'New arrivals']); // the shop-name placeholder shows as "no title"
        expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed, isNull);
        expect(find.text('1 of 3'), findsOneWidget);
        expect(errors, isEmpty, reason: errors.join('\n'));
      });

      testWidgets('move up / down, retitle, remove and save sends the new order (${scale}x)', (tester) async {
        final errors = <String>[];
        await _pump(tester, scale: scale, errors: errors);
        _shopReads = 0;

        await tester.ensureVisible(find.byTooltip('Move up').at(2));
        await tester.tap(find.byTooltip('Move up').at(2)); // "New arrivals" goes up one place
        await tester.pump();
        expect(_titles(tester), ['Eid sale', 'New arrivals', '']);
        await tester.tap(find.byTooltip('Move up').at(1)); // and to the front
        await tester.pump();
        expect(_titles(tester), ['New arrivals', 'Eid sale', '']);
        await tester.tap(find.byTooltip('Move down').at(0)); // then back behind "Eid sale"
        await tester.pump();
        expect(_titles(tester), ['Eid sale', 'New arrivals', '']);

        await tester.enterText(find.byType(TextField).at(2), 'Winter offers');
        await tester.pump();
        await tester.ensureVisible(find.byTooltip('Remove banner').at(0));
        await tester.tap(find.byTooltip('Remove banner').at(0)); // drop "Eid sale"
        await tester.pump();
        await tester.pump();
        expect(_titles(tester), ['New arrivals', 'Winter offers']);
        expect(find.text('2 of 2'), findsOneWidget);

        await tester.ensureVisible(find.byType(PrimaryButton));
        await tester.tap(find.byType(PrimaryButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final sent = _repo.saved.single;
        expect(sent.banners.map((b) => b.title), ['New arrivals', 'Winter offers']);
        expect(sent.banners.map((b) => b.image.split('/').last), ['b3.webp', 'b1.webp']);
        expect(sent.untitled, 'Blue Door Boutique');
        expect(find.text('Banners saved'), findsOneWidget);
        expect(_shopReads, greaterThan(0), reason: 'the store home reads the shop again, so its slider changes');
        // saved: nothing left to save
        expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed, isNull);
        await tester.pump(const Duration(seconds: 5)); // toast timer
        await tester.pump(const Duration(seconds: 1));
        expect(errors, isEmpty, reason: errors.join('\n'));
      });

      testWidgets('adding uploads into the banners folder; at 5 the add tile goes away (${scale}x)', (tester) async {
        final errors = <String>[];
        await _pump(tester, scale: scale, errors: errors);
        for (var i = 0; i < 2; i++) {
          await tester.ensureVisible(find.text('Add photo'));
          await tester.tap(find.text('Add photo'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Choose from gallery'));
          await tester.pumpAndSettle();
        }
        expect(_upload.folders, ['banners', 'banners']);
        expect(_titles(tester), hasLength(5));
        expect(find.text('Add photo'), findsNothing);
        expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed, isNotNull);

        await tester.ensureVisible(find.byType(PrimaryButton));
        await tester.tap(find.byType(PrimaryButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(_repo.saved.single.banners.last.image, 'https://api.cartboat.com/uploads/banners/new2.webp');
        await tester.pump(const Duration(seconds: 6));
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }

    testWidgets('an empty shop is invited to add a first banner, and a refusal is shown without losing the edits', (tester) async {
      final errors = <String>[];
      await _pump(tester, banners: const [], errors: errors, fail: true);
      expect(find.textContaining('No banners yet'), findsOneWidget);
      await tester.tap(find.text('Add photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(PrimaryButton));
      await tester.tap(find.byType(PrimaryButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('The server said no'), findsOneWidget);
      expect(_titles(tester), ['']); // still there
      expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed, isNotNull);
      await tester.pump(const Duration(seconds: 6));
      expect(errors, isEmpty, reason: errors.join('\n'));
    });
  });
}
