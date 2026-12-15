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
import '../../../shared/widgets/toast.dart';
import 'more_widgets.dart';

/// One report the Reports sheet offers. Nothing is built until the person opens it.
class ReportFile {
  const ReportFile({
    required this.titleKey,
    required this.subtitleKey,
    required this.baseName,
    this.pdf,
    this.rows,
    this.pages,
  }) : assert(pdf != null || pages != null);
  final String titleKey;
  final String subtitleKey;

  /// The file name without its ending, e.g. `cartboat-sales-2026-12-01_to_2026-12-07`.
  final String baseName;

  /// A report laid out from text blocks...
  final Future<PdfReport> Function()? pdf;

  /// ...or pages drawn some other way (QR labels).
  final Future<ReportPages> Function()? pages;

  /// The same as a spreadsheet; none for sheets that only make sense printed.
  final Future<List<List<Object?>>> Function()? rows;
}

/// The two kinds of file a report can be saved as.
enum ReportFormat {
  pdf('pdf', 'application/pdf'),
  csv('csv', 'text/csv');

  const ReportFormat(this.ending, this.mimeType);
  final String ending;
  final String mimeType;
}

/// The report drawn as A4 pages (what the preview shows).
Future<ReportPages> reportPages(ReportFile f) async {
  if (f.pages != null) return f.pages!();
  final r = await f.pdf!();
  return renderReportPages(title: r.title, subtitle: r.subtitle, blocks: r.blocks, landscape: r.landscape);
}

/// The bytes of [f] in [format].
Future<Uint8List> reportBytes(ReportFile f, ReportFormat format) async {
  if (format == ReportFormat.csv) return csvBytes(await f.rows!());
  return pagesToPdf(await reportPages(f));
}

/// Saves [bytes] where the person picks (the web downloads it). True when saved.
Future<bool> saveReport(BuildContext context, Uint8List bytes, String name, ReportFormat format) async {
  final saved = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: format.mimeType);
  // the web downloads straight away and reports nothing back
  final ok = saved != null || kIsWeb;
  if (ok && context.mounted) AppToast.success(context, context.tr('rep.dl.saved', {'name': name}));
  return ok;
}

Future<void> shareReport(BuildContext context, Uint8List bytes, String name, ReportFormat format, String subject) =>
    SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: format.mimeType, name: name)],
        fileNameOverrides: [name],
        subject: subject,
      ),
    );

/// Lists the reports; tapping one opens it on A4 pages, where it can be downloaded,
/// shared or closed.
Future<void> showReportDownloads(BuildContext context, List<ReportFile> files) {
  return showMoreSheet<void>(
    context,
    title: context.tr('rep.dl.title'),
    builder: (sheetContext) => _ReportList(files: files),
  );
}

class _ReportList extends StatelessWidget {
  const _ReportList({required this.files});
  final List<ReportFile> files;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr('rep.dl.tapToView'), style: context.text.bodySmall?.copyWith(color: p.muted)),
        const SizedBox(height: 8),
        for (final f in files)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(12)),
              child: AppIcon(PhosphorIconsDuotone.filePdf, color: p.primary, size: 22),
            ),
            title: Text(context.tr(f.titleKey), style: context.text.titleSmall),
            subtitle: Text(
              context.tr(f.subtitleKey),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(color: p.muted),
            ),
            trailing: AppIcon(PhosphorIconsBold.caretRight, color: p.muted, size: 18),
            onTap: () => Navigator.of(
              context,
              rootNavigator: true,
            ).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => ReportPreviewScreen(file: f))),
          ),
      ],
    );
  }
}

/// A report on A4 pages, as it will print. Download (PDF), share, or close; the
/// menu also saves it as a spreadsheet.
class ReportPreviewScreen extends StatefulWidget {
  const ReportPreviewScreen({super.key, required this.file});
  final ReportFile file;

  @override
  State<ReportPreviewScreen> createState() => _ReportPreviewScreenState();
}

enum _Act { download, share, csvSave, csvShare }

class _ReportPreviewScreenState extends State<ReportPreviewScreen> {
  late Future<ReportPages> _pages = reportPages(widget.file);
  Uint8List? _pdf;
  _Act? _busy;

  Future<void> _run(_Act act) async {
    if (_busy != null) return;
    setState(() => _busy = act);
    try {
      final csv = act == _Act.csvSave || act == _Act.csvShare;
      final format = csv ? ReportFormat.csv : ReportFormat.pdf;
      final bytes = csv ? await reportBytes(widget.file, format) : _pdf ??= await pagesToPdf(await _pages);
      if (!mounted) return;
      final name = '${widget.file.baseName}.${format.ending}';
      if (act == _Act.share || act == _Act.csvShare) {
        await shareReport(context, bytes, name, format, context.tr(widget.file.titleKey));
      } else {
        await saveReport(context, bytes, name, format);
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
    return Scaffold(
      backgroundColor: p.surfaceAlt,
      appBar: AppBar(
        leading: IconButton(
          tooltip: context.tr('rep.pv.close'),
          onPressed: () => Navigator.of(context).pop(),
          icon: AppIcon(PhosphorIconsBold.x, size: 22),
        ),
        title: Text(context.tr(widget.file.titleKey)),
        actions: [
          if (widget.file.rows != null)
            PopupMenuButton<_Act>(
              tooltip: context.tr('rep.pv.more'),
              enabled: _busy == null,
              onSelected: _run,
              itemBuilder: (_) => [
                PopupMenuItem(value: _Act.csvSave, child: Text(context.tr('rep.pv.csvSave'))),
                PopupMenuItem(value: _Act.csvShare, child: Text(context.tr('rep.pv.csvShare'))),
              ],
            ),
        ],
      ),
      body: FutureBuilder<ReportPages>(
        future: _pages,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(context.tr('rep.pv.failed'), textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => setState(() => _pages = reportPages(widget.file)),
                      child: Text(context.tr('rep.pv.retry')),
                    ),
                  ],
                ),
              ),
            );
          }
          final pages = snap.data;
          if (pages == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 14),
                  Text(context.tr('rep.pv.preparing'), style: context.text.bodySmall),
                ],
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            itemCount: pages.images.length,
            separatorBuilder: (_, _) => const SizedBox(height: 16),
            itemBuilder: (context, i) => Column(
              children: [
                // pinch to zoom into a page; the page keeps its A4 shape
                InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: AspectRatio(
                    aspectRatio: pages.width / pages.height,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Image.memory(
                        pages.images[i],
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.medium,
                        semanticLabel: context.tr('rep.pv.page', {'n': i + 1, 'total': pages.images.length}),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  context.tr('rep.pv.page', {'n': i + 1, 'total': pages.images.length}),
                  style: context.text.labelSmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy == null ? () => _run(_Act.share) : null,
                  icon: _busy == _Act.share
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : AppIcon(PhosphorIconsBold.shareNetwork, size: 18),
                  label: Text(context.tr('rep.dl.share')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy == null ? () => _run(_Act.download) : null,
                  icon: _busy == _Act.download
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : AppIcon(PhosphorIconsBold.downloadSimple, size: 18),
                  label: Text(context.tr('rep.pv.download')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
