import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/csv.dart';
import '../../../shared/widgets/toast.dart';
import 'more_widgets.dart';

/// One file the Download sheet offers. [rows] is only built when the person asks for it.
class ReportFile {
  const ReportFile({required this.titleKey, required this.subtitleKey, required this.fileName, required this.rows});
  final String titleKey;
  final String subtitleKey;
  final String fileName;
  final Future<List<List<Object?>>> Function() rows;
}

/// Lists the report files, each with "Save to phone" and "Share".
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

  Future<void> _run(ReportFile f, {required bool share}) async {
    if (_busy != null) return;
    setState(() => _busy = f.fileName);
    try {
      final bytes = csvBytes(await f.rows());
      if (!mounted) return;
      if (share) {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile.fromData(bytes, mimeType: 'text/csv', name: f.fileName)],
            fileNameOverrides: [f.fileName],
            subject: context.tr(f.titleKey),
          ),
        );
      } else {
        final saved = await FilePicker.saveFile(fileName: f.fileName, bytes: bytes, mimeType: 'text/csv');
        // the web downloads straight away and reports nothing back
        if (mounted && (saved != null || kIsWeb)) {
          AppToast.success(context, context.tr('rep.dl.saved', {'name': f.fileName}));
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
        Text(context.tr('rep.dl.help'), style: context.text.bodySmall?.copyWith(color: p.muted)),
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
                  child: AppIcon(PhosphorIconsDuotone.fileCsv, color: p.primary, size: 22),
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
                if (_busy == f.fileName)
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
