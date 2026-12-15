import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models/product_form.dart';
import '../../../data/repositories/category_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/image_upload_button.dart';
import '../../../shared/widgets/net_image.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/stock_providers.dart';
import 'more_widgets.dart';

/// The categories products are filed under: add one (or one inside another), rename it,
/// change its picture, or remove it. The list is shared by all shops; a shop changes only its own.
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _changed() {
    ref.invalidate(manageCategoriesProvider);
    ref.invalidate(categoryOptionsProvider);
  }

  Future<void> _open({CategoryOption? editing, CategoryOption? parent}) async {
    final all = ref.read(manageCategoriesProvider).value ?? const <CategoryOption>[];
    final saved = await showMoreSheet<bool>(
      context,
      title: context.tr(editing != null ? 'm.cat.editTitle' : 'm.cat.newTitle'),
      builder: (_) => CategoryForm(editing: editing, parent: parent, all: all),
    );
    if (saved == true) _changed();
  }

  Future<void> _remove(CategoryOption c) async {
    final ok = await confirmMoreAction(
      context,
      title: context.tr('m.cat.removeTitle', {'name': c.name}),
      body: context.tr('m.cat.removeBody'),
      confirmLabel: context.tr('m.cat.remove'),
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(categoryRepositoryProvider).remove(c.id);
      if (!mounted) return;
      AppToast.success(context, context.tr('m.cat.removed'));
      _changed();
    } catch (e) {
      if (mounted) AppToast.error(context, ApiException.from(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final list = ref.watch(manageCategoriesProvider);
    final q = _search.text.trim().toLowerCase();
    return Scaffold(
      appBar: moreAppBar(
        context,
        context.tr('m.cat.title'),
        actions: [
          CircleIconButton(
            tooltip: context.tr('m.cat.new'),
            icon: PhosphorIconsBold.plus,
            size: 40,
            iconSize: 18,
            onTap: () => _open(),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: p.primary,
        onRefresh: () async {
          ref.invalidate(manageCategoriesProvider);
          await ref.read(manageCategoriesProvider.future).then((_) {}).catchError((_) {});
        },
        child: list.when(
          loading: () => ListView(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page),
            children: const [MoreSkeleton(rows: 6, height: 60)],
          ),
          error: (e, _) => ListView(
            children: [ErrorState(error: e, onRetry: () => ref.invalidate(manageCategoriesProvider))],
          ),
          data: (all) {
            final shown = q.isEmpty ? all : all.where((c) => c.fullPath.toLowerCase().contains(q)).toList();
            return ListView(
              padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, moreBottomPad(context)),
              children: [
                Text(context.tr('m.cat.help'), style: context.text.bodySmall?.copyWith(color: p.muted)),
                const SizedBox(height: 12),
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: context.tr('m.cat.search'),
                    prefixIcon: const AppIcon(PhosphorIconsRegular.magnifyingGlass, size: 20),
                  ),
                ),
                const SizedBox(height: 12),
                if (all.isEmpty)
                  EmptyState(
                    icon: PhosphorIconsDuotone.squaresFour,
                    title: context.tr('m.cat.emptyTitle'),
                    message: context.tr('m.cat.emptyBody'),
                    actionLabel: context.tr('m.cat.new'),
                    onAction: () => _open(),
                    compact: true,
                  )
                else if (shown.isEmpty)
                  EmptyState(
                    icon: PhosphorIconsDuotone.magnifyingGlass,
                    title: context.tr('m.cat.noMatch'),
                    message: context.tr('m.cat.noMatchBody'),
                    compact: true,
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: Radii.card,
                      border: Border.all(color: p.line),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < shown.length; i++) ...[
                          if (i > 0) Divider(height: 1, color: p.line),
                          _CategoryRow(
                            category: shown[i],
                            indent: q.isEmpty,
                            onEdit: () => _open(editing: shown[i]),
                            onAddInside: () => _open(parent: shown[i]),
                            onRemove: () => _remove(shown[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

enum _Act { edit, inside, remove }

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.indent,
    required this.onEdit,
    required this.onAddInside,
    required this.onRemove,
  });

  final CategoryOption category;
  final bool indent;
  final VoidCallback onEdit;
  final VoidCallback onAddInside;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = category;
    final left = indent ? (c.depth.clamp(0, 4) * 18.0) : 0.0;
    return InkWell(
      onTap: onEdit,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12 + left, 8, 4, 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 40,
                height: 40,
                child: c.image != null
                    ? NetImage(c.image, decodeWidth: 40)
                    : ColoredBox(
                        color: p.primarySoft,
                        child: Center(
                          child: AppIcon(
                            c.depth == 0 ? PhosphorIconsDuotone.squaresFour : PhosphorIconsDuotone.tag,
                            size: 20,
                            color: p.primary,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                  if (c.depth > 0 || !indent)
                    Text(
                      c.fullPath,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(color: p.muted),
                    ),
                ],
              ),
            ),
            PopupMenuButton<_Act>(
              tooltip: context.tr('m.cat.options'),
              icon: AppIcon(PhosphorIconsBold.dotsThreeVertical, size: 20, color: p.muted),
              onSelected: (a) => switch (a) {
                _Act.edit => onEdit(),
                _Act.inside => onAddInside(),
                _Act.remove => onRemove(),
              },
              itemBuilder: (context) => [
                PopupMenuItem(value: _Act.edit, child: Text(context.tr('m.cat.edit'))),
                PopupMenuItem(value: _Act.inside, child: Text(context.tr('m.cat.addInside'))),
                PopupMenuItem(
                  value: _Act.remove,
                  child: Text(context.tr('m.cat.remove'), style: TextStyle(color: p.danger)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Name, picture and (for a new one) the category it sits inside.
class CategoryForm extends ConsumerStatefulWidget {
  const CategoryForm({super.key, this.editing, this.parent, this.all = const []});

  final CategoryOption? editing;
  final CategoryOption? parent;
  final List<CategoryOption> all;

  @override
  ConsumerState<CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends ConsumerState<CategoryForm> {
  late final _name = TextEditingController(text: widget.editing?.name ?? '');
  late String? _image = widget.editing?.image;
  late String? _parentId = widget.parent?.id;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 2 || name.length > 100) {
      setState(() => _error = context.tr('m.cat.nameError'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(categoryRepositoryProvider);
    try {
      final e = widget.editing;
      if (e != null) {
        await repo.update(e.id, name: name, image: _image);
      } else {
        await repo.create(name: name, parentId: _parentId, image: _image);
      }
      if (!mounted) return;
      AppToast.success(context, context.tr(e != null ? 'm.cat.saved' : 'm.cat.added'));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = ApiException.from(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final creating = widget.editing == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr('m.cat.photo'), style: context.text.labelLarge),
        const SizedBox(height: 8),
        PhotoStrip(
          urls: [?_image],
          max: 1,
          folder: 'categories',
          onChanged: (v) => setState(() => _image = v.isEmpty ? null : v.first),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          maxLength: 100,
          decoration: InputDecoration(labelText: context.tr('m.cat.name'), hintText: context.tr('m.cat.nameHint')),
        ),
        if (creating) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            initialValue: _parentId,
            isExpanded: true,
            decoration: InputDecoration(labelText: context.tr('m.cat.inside')),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text(context.tr('m.cat.top'))),
              for (final c in widget.all)
                DropdownMenuItem<String?>(
                  value: c.id,
                  child: Text(c.fullPath, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: _saving ? null : (v) => setState(() => _parentId = v),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: context.text.bodyMedium?.copyWith(color: p.danger)),
        ],
        const SizedBox(height: 20),
        PrimaryButton(
          label: context.tr(creating ? 'm.cat.add' : 'm.cat.save'),
          loading: _saving,
          onPressed: _saving ? null : _save,
        ),
      ],
    );
  }
}
