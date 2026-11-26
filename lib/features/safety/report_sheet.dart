import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/safety.dart';
import '../../data/repositories/safety_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/toast.dart';

/// Opens the "Report" bottom sheet for a review or a chat message and returns
/// `true` once the report was sent (or the server says it already had it).
///
/// Google Play's user-generated-content policy asks for an in-app way to flag
/// objectionable content: this is it.
Future<bool> showReportSheet(
  BuildContext context, {
  required ReportTarget target,
  required String targetId,
  String? inquiryId,
}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => ReportSheet(target: target, targetId: targetId, inquiryId: inquiryId),
  );
  return sent ?? false;
}

class ReportSheet extends ConsumerStatefulWidget {
  const ReportSheet({super.key, required this.target, required this.targetId, this.inquiryId});

  final ReportTarget target;
  final String targetId;
  final String? inquiryId;

  @override
  ConsumerState<ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<ReportSheet> {
  final _note = TextEditingController();
  ReportReason? _reason;
  bool _busy = false;
  bool _missingReason = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason;
    if (_busy) return;
    if (reason == null) {
      setState(() => _missingReason = true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(safetyRepositoryProvider)
          .report(
            target: widget.target,
            targetId: widget.targetId,
            inquiryId: widget.inquiryId,
            reason: reason,
            note: _note.text,
          );
      if (!mounted) return;
      Navigator.pop(context, true);
      AppToast.success(context, context.tr('s.rep.sent'));
    } catch (e) {
      if (!mounted) return;
      final err = ApiException.from(e);
      if (err.statusCode == 409) {
        // reported before: nothing more to do, say so in the person's language
        Navigator.pop(context, true);
        AppToast.success(context, context.tr('s.rep.already'));
        return;
      }
      setState(() => _busy = false);
      AppToast.error(context, err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final titleKey = widget.target == ReportTarget.inquiryMessage ? 's.rep.message_title' : 's.rep.review_title';
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(header: true, child: Text(context.tr(titleKey), style: context.text.titleLarge)),
            const SizedBox(height: 4),
            Text(context.tr('s.rep.why'), style: context.text.bodyMedium?.copyWith(color: p.muted)),
            const SizedBox(height: 10),
            for (final r in ReportReason.values)
              _ReasonTile(
                label: context.tr(r.labelKey),
                selected: _reason == r,
                onTap: () => setState(() {
                  _reason = r;
                  _missingReason = false;
                }),
              ),
            if (_missingReason)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(context.tr('s.rep.pick'), style: context.text.bodySmall?.copyWith(color: p.danger)),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              minLines: 2,
              maxLines: 4,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: context.tr('s.rep.note')),
            ),
            const SizedBox(height: 8),
            PrimaryButton(label: context.tr('s.rep.submit'), loading: _busy, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}

/// One reason: a radio-style row that is at least 48dp tall.
class _ReasonTile extends StatelessWidget {
  const _ReasonTile({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      child: Pressable(
        onTap: onTap,
        scale: 0.99,
        selected: selected,
        semanticLabel: label,
        minTapTarget: kMinTapTarget,
        child: Container(
          constraints: const BoxConstraints(minHeight: kMinTapTarget),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              ExcludeSemantics(
                child: AppIcon(
                  selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                  size: 22,
                  color: selected ? p.primary : p.muted,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: context.text.bodyLarge)),
            ],
          ),
        ),
      ),
    );
  }
}
