import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/router/merchant_paths.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models/merchant_reports.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/skeleton.dart';

/// The back button of every screen opened from the More tab: back when there is somewhere to
/// go, otherwise the More tab itself (a deep link has no history).
void moreBack(BuildContext context) => context.canPop() ? context.pop() : context.go(MPaths.more);

AppBar moreAppBar(BuildContext context, String title, {List<Widget> actions = const []}) => AppBar(
  leadingWidth: 64,
  leading: Center(
    child: CircleIconButton(
      tooltip: context.tr('f.back'),
      icon: PhosphorIconsBold.arrowLeft,
      size: 40,
      iconSize: 18,
      onTap: () => moreBack(context),
    ),
  ),
  title: Text(title),
  actions: [...actions, const SizedBox(width: 8)],
);

/// Bottom padding that clears the floating merchant navigation bar.
double moreBottomPad(BuildContext context) => MediaQuery.paddingOf(context).bottom + 96;

/// A titled card holding a list of tiles.
class MoreGroup extends StatelessWidget {
  const MoreGroup({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(title, style: context.text.labelMedium?.copyWith(color: p.muted, fontWeight: FontWeight.w700)),
        ),
        Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: Radii.card,
            border: Border.all(color: p.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Divider(height: 1, indent: 64, color: p.line),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One row: icon tile, title, optional subtitle and unread badge, chevron. At least 56dp tall.
class MoreTile extends StatelessWidget {
  const MoreTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.danger = false,
    this.badge = 0,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool danger;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = danger ? p.danger : p.primary;
    return Semantics(
      button: true,
      label: title,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: danger ? p.dangerSoft : p.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: AppIcon(icon, color: color, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: context.text.titleSmall?.copyWith(color: danger ? p.danger : p.ink)),
                        if (subtitle != null) Text(subtitle!, style: context.text.bodySmall),
                      ],
                    ),
                  ),
                  if (badge > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(Radii.pill)),
                      child: Text(
                        badge > 99 ? '99+' : '$badge',
                        style: context.text.labelSmall?.copyWith(color: p.onPrimary),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (onTap != null) AppIcon(PhosphorIconsBold.caretRight, size: 14, color: p.muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Today / This week / This month, as big chips (48dp).
class PeriodChips extends StatelessWidget {
  const PeriodChips({super.key, required this.selected, required this.onChanged});

  final ReportPeriod selected;
  final ValueChanged<ReportPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final period in ReportPeriod.values) ...[
          Expanded(
            child: ChoiceChipTile(
              label: context.tr(period.labelKey),
              selected: period == selected,
              onTap: () => onChanged(period),
            ),
          ),
          if (period != ReportPeriod.values.last) const SizedBox(width: 8),
        ],
      ],
    );
  }
}

/// A pill-shaped selectable chip with a 48dp touch target.
class ChoiceChipTile extends StatelessWidget {
  const ChoiceChipTile({super.key, required this.label, required this.selected, required this.onTap, this.icon});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: label,
      minTapTarget: kMinTapTarget,
      child: AnimatedContainer(
        duration: Motion.fast,
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? p.primary : p.surface,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: selected ? p.primary : p.fieldLine),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[AppIcon(icon, size: 16, color: selected ? p.onPrimary : p.muted), const SizedBox(width: 6)],
              Text(
                label,
                maxLines: 1,
                style: context.text.labelMedium?.copyWith(
                  color: selected ? p.onPrimary : p.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A number with a caption: the building block of the report grids.
class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.label, required this.value, this.icon, this.color, this.hint});

  final String label;
  final String value;
  final IconData? icon;
  final Color? color;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tone = color ?? p.primary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: Radii.card,
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(9)),
                  child: AppIcon(icon, size: 16, color: tone),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: context.text.titleLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint!, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
          ],
        ],
      ),
    );
  }
}

/// Two cards per row; a lone last card keeps its half width.
class StatGrid extends StatelessWidget {
  const StatGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: children[i]),
              const SizedBox(width: 10),
              Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox.shrink()),
            ],
          ),
        ),
      );
      if (i + 2 < children.length) rows.add(const SizedBox(height: 10));
    }
    return Column(children: rows);
  }
}

/// A section label inside a scrolling screen.
class MoreSectionTitle extends StatelessWidget {
  const MoreSectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Row(
        children: [
          Expanded(child: Text(text, style: context.text.titleMedium)),
          ?trailing,
        ],
      ),
    );
  }
}

/// Grey blocks while a section loads.
class MoreSkeleton extends StatelessWidget {
  const MoreSkeleton({super.key, this.rows = 3, this.height = 72});
  final int rows;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: Column(
        children: [
          for (var i = 0; i < rows; i++) ...[
            Skeleton(height: height, radius: 18),
            if (i < rows - 1) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

/// Bottom-sheet scaffold with a drag handle, title and keyboard-aware padding.
Future<T?> showMoreSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, MediaQuery.viewInsetsOf(sheetContext).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: sheetContext.text.titleLarge),
            const SizedBox(height: 16),
            builder(sheetContext),
          ],
        ),
      ),
    ),
  );
}

/// Asks "are you sure?"; true when the person confirms.
Future<bool> confirmMoreAction(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  bool danger = true,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(dialogContext.tr('f.cancel'))),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          style: danger ? TextButton.styleFrom(foregroundColor: dialogContext.palette.danger) : null,
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}
