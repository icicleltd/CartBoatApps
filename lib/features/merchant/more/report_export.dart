import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/csv.dart';
import '../../../core/utils/report_pdf.dart';
import '../../../data/models/report_pdf_docs.dart';
import '../../../shared/widgets/segmented_tabs.dart';
import '../../../shared/widgets/toast.dart';
import 'more_widgets.dart';

/// One report the Download sheet offers, as a PDF or a spreadsheet (CSV). Nothing is built
/// until the person asks for it.
class ReportFile {
  const ReportFile({
    required this.titleKey,
    required this.subtitleKey,
    required this.baseName,
    required this.pdf,
    required this.rows,
  });
  final String titleKey;
  final String subtitleKey;

  /// The file name without its ending, e.g. `cartboat-sales-2026-12-01_to_2026-12-07`.
  final String baseName;
  final Future<PdfReport> Function() pdf;
  final Future<List<List<Object?>>> Function() rows;
}

/// The two kinds of file a report can be saved as.
enum ReportFormat {
  pdf('rep.dl.pdf', 'pdf', 'application/pdf'),
  csv('rep.dl.csv', 'csv', 'text/csv');

  const ReportFormat(this.labelKey, this.ending, this.mimeType);
  final String labelKey;
  final String ending;
  final String mimeType;
}

/// The bytes of [f] in [format].
Future<Uint8List> reportBytes(ReportFile f, ReportFormat format) async {
  if (format == ReportFormat.csv) return csvBytes(await f.rows());
  final r = await f.pdf();
  return buildReportPdf(title: r.title, subtitle: r.subtitle, blocks: r.blocks, landscape: r.landscape);
}

/// Lists the report files, each with "Save to phone" and "Share"; PDF unless the person picks
/// a spreadsheet.
Future<void> showReportDownloads(BuildContext context, List<ReportFile> files) {
  return showMoreSheet<void>(
    context,
    title: context.tr('rep.dl.title'),
    builder: (sheetContext) => _DownloadList(files: files),
  );
}

class _DownloadList extends StatefulWidget {
  const _DownloadList({required this.files});
  final List<ReportFile> files;

  @override
  State<_DownloadList> createState() => _DownloadListState();
}

class _DownloadListState extends State<_DownloadList> {
  String? _busy;
  ReportFormat _format = ReportFormat.pdf;

  Future<void> _run(ReportFile f, {required bool share}) async {
    if (_busy != null) return;
    final format = _format;
    final name = '${f.baseName}.${format.ending}';
    setState(() => _busy = f.baseName);
    try {
      final bytes = await reportBytes(f, format);
      if (!mounted) return;
      if (share) {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile.fromData(bytes, mimeType: format.mimeType, name: name)],
            fileNameOverrides: [name],
            subject: context.tr(f.titleKey),
          ),
        );
      } else {
        final saved = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: format.mimeType);
        // the web downloads straight away and reports nothing back
        if (mounted && (saved != null || kIsWeb)) {
          AppToast.success(context, context.tr('rep.dl.saved', {'name': name}));
        }
      }
    } catch (e) {
      if (mounted) AppToast.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedTabs(
          labels: [for (final f in ReportFormat.values) context.tr(f.labelKey)],
          index: _format.index,
          onChanged: (i) => setState(() => _format = ReportFormat.values[i]),
        ),
        const SizedBox(height: 10),
        Text(
          context.tr(_format == ReportFormat.pdf ? 'rep.dl.helpPdf' : 'rep.dl.help'),
          style: context.text.bodySmall?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 10),
        for (final f in widget.files)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(12)),
                  child: AppIcon(
                    _format == ReportFormat.pdf ? PhosphorIconsDuotone.filePdf : PhosphorIconsDuotone.fileCsv,
                    color: p.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.tr(f.titleKey), style: context.text.titleSmall),
                      Text(
                        context.tr(f.subtitleKey),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(color: p.muted),
                      ),
                    ],
                  ),
                ),
                if (_busy == f.baseName)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)),
                  )
                else ...[
                  IconButton(
                    tooltip: context.tr('rep.dl.save'),
                    onPressed: _busy == null ? () => _run(f, share: false) : null,
                    icon: AppIcon(PhosphorIconsBold.downloadSimple, color: p.primary, size: 22),
                  ),
                  IconButton(
                    tooltip: context.tr('rep.dl.share'),
                    onPressed: _busy == null ? () => _run(f, share: true) : null,
                    icon: AppIcon(PhosphorIconsBold.shareNetwork, color: p.primary, size: 22),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
