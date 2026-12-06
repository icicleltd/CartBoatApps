import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';

/// The server keeps at most this many (`MAX_BANNERS` in the backend's seller validation).
const kMaxShopBanners = 5;

/// One picture of the shop page's slider. The server requires a title (1 to 60 letters); the
/// description is kept as it was so saving from the app never wipes what the website set.
class ShopBanner {
  const ShopBanner({required this.image, this.title = '', this.description = ''});

  final String image;
  final String title;
  final String description;

  factory ShopBanner.fromJson(Json j) => ShopBanner(
    image: str(j['image']),
    title: str(j['title']).trim(),
    description: str(j['description']),
  );
}

/// Reads and saves the banners of the signed-in shop (`GET /seller/my-company`,
/// `PATCH /seller/update-profile` with the whole `banner` array: the server replaces the list
/// and numbers it in the order sent).
class ShopBannerRepository {
  ShopBannerRepository(this._api);
  final ApiClient _api;

  Future<List<ShopBanner>> load() async {
    final res = await _api.get('/seller/my-company');
    final raw = asJsonList(asJson(res['data'])['banner']);
    final sorted = [...raw]..sort((a, b) => intOf(a['orderNumber']).compareTo(intOf(b['orderNumber'])));
    return [for (final j in sorted) ShopBanner.fromJson(j)].where((b) => b.image.isNotEmpty).toList();
  }

  /// Sends the whole list. A banner without a title gets [untitled] (the server insists on one).
  Future<void> save(List<ShopBanner> banners, {required String untitled}) async {
    assert(banners.length <= kMaxShopBanners);
    await _api.patch(
      '/seller/update-profile',
      body: {
        'banner': [
          for (var i = 0; i < banners.length; i++)
            {
              'title': banners[i].title.trim().isEmpty ? untitled : banners[i].title.trim(),
              'description': banners[i].description,
              'image': banners[i].image,
              'orderNumber': i + 1,
            },
        ],
      },
    );
  }
}

final shopBannerRepositoryProvider = Provider((ref) => ShopBannerRepository(ref.watch(apiClientProvider)));

/// What the shop currently shows. Invalidate after a save.
final shopBannersProvider = FutureProvider.autoDispose<List<ShopBanner>>(
  (ref) => ref.watch(shopBannerRepositoryProvider).load(),
);
