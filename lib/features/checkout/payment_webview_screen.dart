import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/config/env.dart';

/// Hosts the SSLCommerz payment page. The backend redirects the buyer to
/// `<api>/payments/sslcommerz/result/{success|fail|cancel}` when finished; we
/// watch for exactly that URL and pop. The result is only a HINT: the caller
/// must always verify with `/payments/status/:tranId`.
class PaymentWebViewScreen extends StatefulWidget {
  const PaymentWebViewScreen({super.key, required this.url});
  final String url;

  @override
  State<PaymentWebViewScreen> createState() => _PaymentWebViewScreenState();
}

class _PaymentWebViewScreenState extends State<PaymentWebViewScreen> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _done = false;
  bool _failed = false;
  String? _failMessage;

  /// Matches only the backend's own result page (same origin as the API).
  static RegExp _resultMatcher() {
    final api = Uri.parse(Env.apiBaseUrl);
    final origin = '${api.scheme}://${api.authority}';
    final base = api.path.endsWith('/') ? api.path.substring(0, api.path.length - 1) : api.path;
    return RegExp('^${RegExp.escape(origin)}${RegExp.escape(base)}/payments/sslcommerz/result/(success|fail|cancel)(?:[/?#]|\$)');
  }

  static final _result = _resultMatcher();

  bool get _hasUrl => widget.url.trim().isNotEmpty && Uri.tryParse(widget.url)?.hasScheme == true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final m = _result.firstMatch(request.url);
            if (m != null) {
              _finish(m.group(1) == 'success');
              return NavigationDecision.prevent;
            }
            final scheme = Uri.tryParse(request.url)?.scheme.toLowerCase() ?? '';
            // intent:, bkash:, nagad:, market: … would show a raw "unknown scheme"
            // error page. There is no external launcher in the app, so block them.
            if (scheme != 'http' && scheme != 'https' && scheme != 'about' && scheme != 'data' && scheme != 'blob') {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (e) {
            // Sub-resources (images, trackers) failing is normal: only the page itself matters.
            if (e.isForMainFrame ?? true) _showError('The payment page could not be loaded. Check your connection.');
          },
          onHttpError: (e) {
            final code = e.response?.statusCode ?? 0;
            if (code >= 500) _showError('The payment page is temporarily unavailable.');
          },
        ),
      );
    if (_hasUrl) {
      _controller.loadRequest(Uri.parse(widget.url));
    } else {
      _failed = true;
      _failMessage = 'We could not open the payment page.';
      _loading = false;
    }
  }

  void _showError(String message) {
    if (!mounted || _done) return;
    setState(() {
      _failed = true;
      _failMessage = message;
      _loading = false;
    });
  }

  void _retry() {
    if (!_hasUrl) return;
    setState(() {
      _failed = false;
      _failMessage = null;
      _loading = true;
    });
    _controller.loadRequest(Uri.parse(widget.url));
  }

  void _finish(bool success) {
    if (_done || !mounted) return;
    _done = true;
    context.pop(success);
  }

  Future<void> _confirmExit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave payment?'),
        content: const Text(
          'Your order stays unpaid. You can pay again from My orders, or it will be released automatically.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leave')),
        ],
      ),
    );
    if (leave == true) _finish(false);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Nothing to lose when the page never loaded.
        if (_failed) {
          _finish(false);
        } else {
          _confirmExit();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Secure payment'),
          leading: IconButton(
            tooltip: 'Close payment',
            icon: const Icon(Icons.close),
            onPressed: _failed ? () => _finish(false) : _confirmExit,
          ),
        ),
        body: _failed
            ? _ErrorView(message: _failMessage ?? 'Something went wrong.', onRetry: _hasUrl ? _retry : null, onClose: () => _finish(false))
            : Stack(
                children: [
                  WebViewWidget(controller: _controller),
                  if (_loading) const LinearProgressIndicator(),
                ],
              ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry, required this.onClose});
  final String message;
  final VoidCallback? onRetry;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off_rounded, size: 44),
            const SizedBox(height: 14),
            Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 20),
            if (onRetry != null) FilledButton(onPressed: onRetry, child: const Text('Try again')),
            TextButton(onPressed: onClose, child: const Text('Close')),
          ],
        ),
      ),
    );
  }
}
