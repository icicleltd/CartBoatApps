import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Hosts the SSLCommerz payment page. The backend redirects the buyer to
/// `<api>/payments/sslcommerz/result/{success|fail|cancel}` when finished; we
/// watch for exactly that URL and pop. The result is only a HINT: the caller
/// must always verify with `/payments/status/:tranId`.
/// How the payment screen closed. [left] means the person chose to leave
/// (no point waiting for the gateway); the others are only hints.
enum PaymentExit { success, notCompleted, left }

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

  /// The backend redirects to `<API_PUBLIC_URL>/api/v1/payments/sslcommerz/result/...`.
  /// `API_PUBLIC_URL` (what SSLCommerz can reach) is not always the host the app
  /// talks to (tunnels, proxies, a CDN), so match on the path only. This is just a
  /// hint to close the WebView: the real outcome always comes from
  /// `/payments/status/:tranId`, so a spoofed URL can't mark anything as paid.
  static final _result = RegExp(r'^https?://[^/]+/api/v1/payments/sslcommerz/result/(success|fail|cancel)(?:[/?#]|$)');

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
              _finish(m.group(1) == 'success' ? PaymentExit.success : PaymentExit.notCompleted);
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

  void _finish(PaymentExit exit) {
    if (_done || !mounted) return;
    _done = true;
    context.pop(exit);
  }

  Future<void> _confirmExit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave payment?'),
        content: const Text(
          'Your order stays unpaid and is released automatically if you do not finish paying. '
          'If you already paid, it will still show up in My orders.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leave')),
        ],
      ),
    );
    if (leave == true) _finish(PaymentExit.left);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Nothing to lose when the page never loaded.
        if (_failed) {
          _finish(PaymentExit.notCompleted);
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
            onPressed: _failed ? () => _finish(PaymentExit.notCompleted) : _confirmExit,
          ),
        ),
        body: _failed
            ? _ErrorView(
                message: _failMessage ?? 'Something went wrong.',
                onRetry: _hasUrl ? _retry : null,
                onClose: () => _finish(PaymentExit.notCompleted),
              )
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
