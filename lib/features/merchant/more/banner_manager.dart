import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/shop_banner_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/image_upload_button.dart';
import '../../../shared/widgets/net_image.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/merchant_providers.dart';
import 'more_widgets.dart';

/// One banner being edited: its picture, the text the server keeps, and the title field.
class _Draft {
  _Draft({required this.image, String title = '', this.description = ''}) : title = TextEditingController(text: title);
  final String image;
  final String description;
  final TextEditingController title;
}

/// The pictures that slide across the top of the shop page: add, remove, move up / down, give each
/// an optional title, then save the whole list in one request.
class BannerManager extends ConsumerStatefulWidget {
  const BannerManager({super.key});

  @override
  ConsumerState<BannerManager> createState() => _BannerManagerState();
}

class _BannerManagerState extends ConsumerState<BannerManager> {
  final _items = <_Draft>[];
  List<(String, String)> _saved = const [];
  bool _ready = false;
  bool _saving = false;

  /// Banners the server needs a title for get the shop name; on the way back that name is
  /// shown as "no title" again.
  String get _untitled => ref.read(myShopProvider).value?.shop.name.trim().isNotEmpty == true
      ? ref.read(myShopProvider).value!.shop.name.trim()
      : Strings.active.t('m.more.bn.untitled');

  @override
  void dispose() {
    for (final d in _items) {
      d.title.dispose();
    }
    super.dispose();
  }

  List<(String, String)> _snapshot() => [for (final d in _items) (d.image, d.title.text.trim())];

  bool get _dirty {
    final now = _snapshot();
    if (now.length != _saved.length) return true;
    for (var i = 0; i < now.length; i++) {
      if (now[i] != _saved[i]) return true;
    }
    return false;
  }

  void _load(List<ShopBanner> banners) {
    final untitled = _untitled;
    for (final d in _items) {
      d.title.dispose();
    }
    _items
      ..clear()
      ..addAll([
        for (final b in banners) _Draft(image: b.image, title: b.title == untitled ? '' : b.title, description: b.description),
      ]);
    _saved = _snapshot();
    _ready = true;
  }

  void _move(int i, int by) {
    final j = i + by;
    if (j < 0 || j >= _items.length) return;
    setState(() => _items.insert(j, _items.removeAt(i)));
  }

  void _remove(int i) {
    final d = _items[i];
    setState(() => _items.removeAt(i));
    // the field may still be on screen for one more frame
    WidgetsBinding.instance.addPostFrameCallback((_) => d.title.dispose());
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await ref
          .read(shopBannerRepositoryProvider)
          .save([for (final d in _items) ShopBanner(image: d.image, title: d.title.text, description: d.description)], untitled: _untitled);
      if (!mounted) return;
      _saved = _snapshot();
      ref.invalidate(shopBannersProvider);
      ref.invalidate(myShopProvider); // the store home slider reads the shop
      setState(() => _saving = false);
      AppToast.success(context, context.tr('m.more.bn.saved'));
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final async = ref.watch(shopBannersProvider);
    // wait for the shop too (its name marks "no title"); if it cannot load, "Banner" is used
    final shopLoading = ref.watch(myShopProvider).isLoading;
    if (!_ready && async.hasValue && !shopLoading) _load(async.requireValue);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('m.more.bn.title'), style: context.text.titleSmall),
        const SizedBox(height: 4),
        Text(context.tr('m.more.bn.hint', {'n': kMaxShopBanners}), style: context.text.bodySmall),
        const SizedBox(height: 10),
        if (!_ready && async.hasError)
          ErrorState(error: async.error!, onRetry: () => ref.invalidate(shopBannersProvider), compact: true)
        else if (!_ready)
          const MoreSkeleton(rows: 1, height: 150)
        else ...[
          if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(context.tr('m.more.bn.empty'), style: context.text.bodyMedium?.copyWith(color: p.muted)),
            ),
          for (var i = 0; i < _items.length; i++)
            Padding(
              key: ObjectKey(_items[i]),
              padding: const EdgeInsets.only(bottom: 12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                      child: AspectRatio(aspectRatio: 16 / 6, child: NetImage(_items[i].image, decodeWidth: 720)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                      child: TextField(
                        controller: _items[i].title,
                        maxLength: 60,
                        onChanged: (_) => setState(() {}),
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(labelText: context.tr('m.more.bn.titleField'), counterText: ''),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 4, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.tr('m.more.bn.position', {'i': i + 1, 'n': _items.length}),
                              style: context.text.bodySmall,
                            ),
                          ),
                          IconButton(
                            tooltip: context.tr('m.more.bn.up'),
                            onPressed: i == 0 ? null : () => _move(i, -1),
                            icon: const AppIcon(PhosphorIconsRegular.arrowUp, size: 20),
                          ),
                          IconButton(
                            tooltip: context.tr('m.more.bn.down'),
                            onPressed: i == _items.length - 1 ? null : () => _move(i, 1),
                            icon: const AppIcon(PhosphorIconsRegular.arrowDown, size: 20),
                          ),
                          IconButton(
                            tooltip: context.tr('m.more.bn.remove'),
                            onPressed: () => _remove(i),
                            icon: AppIcon(PhosphorIconsRegular.trash, size: 20, color: p.danger),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_items.length < kMaxShopBanners)
            PhotoStrip(
              urls: const [],
              max: 1,
              folder: 'banners',
              onChanged: (urls) {
                if (urls.isEmpty) return;
                setState(() => _items.add(_Draft(image: urls.last)));
              },
            ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: context.tr('m.more.bn.save'),
            loading: _saving,
            onPressed: _dirty ? _save : null,
          ),
        ],
      ],
    );
  }
}
