import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/upload_repository.dart';
import 'net_image.dart';
import 'pressable.dart';
import 'toast.dart';

/// A row of picture tiles with a "+" tile: pick from the camera or the gallery, upload to the
/// server and hand the new https URL to [onChanged]. The first picture is the cover; tap another
/// one to make it the cover, tap the cross to remove it.
///
/// Reusable: `folder` is the upload folder the server files the picture under.
class PhotoStrip extends ConsumerStatefulWidget {
  const PhotoStrip({
    super.key,
    required this.urls,
    required this.onChanged,
    this.max = 5,
    this.folder = 'products',
    this.errorText,
  });

  final List<String> urls;
  final ValueChanged<List<String>> onChanged;
  final int max;
  final String folder;
  final String? errorText;

  @override
  ConsumerState<PhotoStrip> createState() => _PhotoStripState();
}

class _PhotoStripState extends ConsumerState<PhotoStrip> {
  int _uploading = 0;

  bool get _full => widget.urls.length + _uploading >= widget.max;

  Future<void> _add(bool camera) async {
    try {
      final photo = await ref.read(photoSourceProvider).pick(camera: camera);
      if (photo == null || !mounted) return;
      setState(() => _uploading++);
      final url = await ref.read(uploadRepositoryProvider).uploadImage(photo, folder: widget.folder);
      if (!mounted) return;
      widget.onChanged([...widget.urls, url]);
    } catch (e) {
      if (mounted) AppToast.error(context, e);
    } finally {
      if (mounted) setState(() => _uploading--);
    }
  }

  void _chooseSource() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const AppIcon(PhosphorIconsRegular.camera),
              title: Text(ctx.tr('m.stock.photos.camera')),
              onTap: () {
                Navigator.pop(ctx);
                _add(true);
              },
            ),
            ListTile(
              leading: const AppIcon(PhosphorIconsRegular.images),
              title: Text(ctx.tr('m.stock.photos.gallery')),
              onTap: () {
                Navigator.pop(ctx);
                _add(false);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _remove(int i) => widget.onChanged([...widget.urls]..removeAt(i));

  void _makeCover(int i) {
    final next = [...widget.urls];
    final url = next.removeAt(i);
    widget.onChanged([url, ...next]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const size = 84.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: size + 6,
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < widget.urls.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 10, top: 6),
                  child: SizedBox(
                    width: size,
                    height: size,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: Pressable(
                            onTap: i == 0 ? null : () => _makeCover(i),
                            semanticLabel: i == 0 ? context.tr('m.stock.photos.cover') : context.tr('m.stock.photos.makeCover'),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: i == 0 ? p.primary : p.line, width: i == 0 ? 2 : 1),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: NetImage(widget.urls[i], decodeWidth: size),
                              ),
                            ),
                          ),
                        ),
                        if (i == 0)
                          Positioned(
                            left: 6,
                            bottom: 6,
                            child: DecoratedBox(
                              decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(8)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                child: Text(
                                  context.tr('m.stock.photos.cover'),
                                  style: TextStyle(color: p.onPrimary, fontSize: 10, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          right: -6,
                          top: -6,
                          child: Pressable(
                            onTap: () => _remove(i),
                            semanticLabel: context.tr('m.stock.photos.remove'),
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle, border: Border.all(color: p.surface, width: 2)),
                              child: AppIcon(PhosphorIconsBold.x, size: 11, color: p.surface),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              for (var i = 0; i < _uploading; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 10, top: 6),
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(14)),
                    child: const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))),
                  ),
                ),
              if (!_full)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Pressable(
                    onTap: _chooseSource,
                    semanticLabel: context.tr('m.stock.photos.add'),
                    child: Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        color: p.primarySoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: p.primary.withValues(alpha: 0.5)),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AppIcon(PhosphorIconsRegular.camera, color: p.primary, size: 24),
                          const SizedBox(height: 4),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                context.tr('m.stock.photos.add'),
                                maxLines: 1,
                                style: context.text.labelSmall?.copyWith(color: p.primary, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (widget.errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(widget.errorText!, style: context.text.bodySmall?.copyWith(color: p.danger, fontWeight: FontWeight.w600)),
          ),
      ],
    );
  }
}
