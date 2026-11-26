import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/config/env.dart';
import '../../core/l10n/strings.dart';

/// The two policy pages every store listing and sign-up flow needs.
enum LegalKind {
  terms('/terms', 'legal.terms'),
  privacy('/privacy-policy', 'legal.privacy'),

  /// Web fallback for deleting an account without the app (Play Store requirement).
  deleteAccount('/delete-account', 's.del.web_title');

  const LegalKind(this.path, this.titleKey);

  /// Page on the CartBoat website (the single source of truth for the text).
  final String path;
  final String titleKey;

  Uri get uri => Uri.parse('${Env.webBaseUrl}$path');

  static LegalKind? fromName(String? name) {
    for (final k in values) {
      if (k.name == name) return k;
    }
    return null;
  }
}

/// Shows a CartBoat policy page inside the app (no external browser, no extra
/// plugin: it reuses the WebView the payment screen already depends on).
class LegalPageScreen extends StatefulWidget {
  const LegalPageScreen({super.key, required this.kind});
  final LegalKind kind;

  @override
  State<LegalPageScreen> createState() => _LegalPageScreenState();
}

class _LegalPageScreenState extends State<LegalPageScreen> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final host = widget.kind.uri.host;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          // Policy pages only: anything leaving the site is blocked.
          onNavigationRequest: (r) =>
              Uri.tryParse(r.url)?.host == host ? NavigationDecision.navigate : NavigationDecision.prevent,
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (e) {
            if ((e.isForMainFrame ?? true) && mounted) {
              setState(() {
                _failed = true;
                _loading = false;
              });
            }
          },
        ),
      )
      ..loadRequest(widget.kind.uri);
  }

  void _retry() {
    setState(() {
      _failed = false;
      _loading = true;
    });
    _controller.loadRequest(widget.kind.uri);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr(widget.kind.titleKey)),
        leading: IconButton(
          tooltip: context.tr('f.back'),
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.canPop() ? context.pop() : Navigator.of(context).maybePop(),
        ),
      ),
      body: _failed
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.wifi_off_rounded, size: 44),
                    const SizedBox(height: 14),
                    Text(
                      context.tr('f.this_page_could_not_be_loaded'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 20),
                    FilledButton(onPressed: _retry, child: Text(context.tr('f.try_again'))),
                  ],
                ),
              ),
            )
          : Stack(
              children: [
                WebViewWidget(controller: _controller),
                if (_loading) const LinearProgressIndicator(),
              ],
            ),
    );
  }
}
