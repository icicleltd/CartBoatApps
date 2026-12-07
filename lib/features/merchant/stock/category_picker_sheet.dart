import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/product_form.dart';
import '../../../shared/widgets/common.dart';
import '../../../state/stock_providers.dart';

/// Opens the category picker; null when dismissed.
Future<CategoryOption?> pickCategory(BuildContext context, {String? selectedId}) {
  return showModalBottomSheet<CategoryOption>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => CategoryPickerSheet(selectedId: selectedId),
  );
}

/// The categories a product can go in, as an indented, searchable list. Shops only pick from
/// what already exists; new categories are made by the CartBoat admin.
class CategoryPickerSheet extends ConsumerStatefulWidget {
  const CategoryPickerSheet({super.key, this.selectedId});
  final String? selectedId;

  @override
  ConsumerState<CategoryPickerSheet> createState() => _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends ConsumerState<CategoryPickerSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final options = ref.watch(categoryOptionsProvider);
    final needle = _search.text.trim().toLowerCase();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  Expanded(child: Text(context.tr('m.stock.category.pick'), style: context.text.titleLarge)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: context.tr('m.stock.category.search'),
                  prefixIcon: const AppIcon(PhosphorIconsRegular.magnifyingGlass, size: 20),
                ),
              ),
            ),
            Expanded(
              child: options.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ErrorState(error: e, compact: true, onRetry: () => ref.invalidate(categoryOptionsProvider)),
                data: (all) {
                  final list = needle.isEmpty ? all : all.where((c) => c.fullPath.toLowerCase().contains(needle)).toList();
                  if (list.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          context.tr(all.isEmpty ? 'm.stock.category.none' : 'm.stock.category.noMatch'),
                          textAlign: TextAlign.center,
                          style: context.text.bodyMedium?.copyWith(color: p.muted),
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final c = list[i];
                      final selected = c.id == widget.selectedId;
                      return ListTile(
                        contentPadding: EdgeInsets.only(left: 20.0 + c.depth * 18, right: 20),
                        minVerticalPadding: 10,
                        title: Text(needle.isEmpty ? c.name : c.fullPath, style: context.text.bodyLarge?.copyWith(fontWeight: selected ? FontWeight.w800 : FontWeight.w500)),
                        trailing: selected ? AppIcon(PhosphorIconsFill.checkCircle, color: p.primary) : null,
                        onTap: () => Navigator.pop(context, c),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
