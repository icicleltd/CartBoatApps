import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/order.dart';
import '../../data/models/tracking.dart';
import '../../data/repositories/order_repository.dart';
import '../../data/repositories/tracking_repository.dart';
import '../../state/order_providers.dart';
import '../../shared/widgets/common.dart';
import '../../state/auth_controller.dart';
import '../../core/l10n/strings.dart';

class OrderSuccessScreen extends ConsumerStatefulWidget {
  const OrderSuccessScreen({super.key, this.orders = const [], this.orderId, this.token});

  /// What checkout just created (not available after a process restart).
  final List<PlacedOrder> orders;

  /// Fallbacks carried in the URL so the screen can rebuild itself from the server.
  final String? orderId;
  final String? token;

  @override
  ConsumerState<OrderSuccessScreen> createState() => _OrderSuccessScreenState();
}

class _OrderSuccessScreenState extends ConsumerState<OrderSuccessScreen> with TickerProviderStateMixin {
  late final AnimationController _check = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final AnimationController _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      _check.forward();
      _burst.forward();
      HapticFeedback.heavyImpact();
    });
  }

  @override
  void dispose() {
    _check.dispose();
    _burst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final signedIn = ref.watch(isSignedInProvider);

    // What the server knows about this order: used to rebuild the screen after a
    // restart and to find out how many shop packages it was split into.
    final id = (widget.orderId != null && widget.orderId!.isNotEmpty)
        ? widget.orderId
        : (widget.orders.isNotEmpty ? widget.orders.first.id : null);
    final token = (widget.token != null && widget.token!.isNotEmpty)
        ? widget.token
        : widget.orders.where((o) => o.trackingToken != null).map((o) => o.trackingToken).firstOrNull;
    Order? detail;
    TrackedOrder? tracked;
    if (signedIn && id != null && id.isNotEmpty) {
      detail = ref.watch(orderDetailProvider(id)).value;
    } else if (token != null && token.isNotEmpty) {
      tracked = ref.watch(trackedOrderByTokenProvider(token)).value;
    }

    // (order number, amount) rows: from checkout when we have it, else from the server.
    final rows = <(String, double)>[
      if (widget.orders.isNotEmpty)
        for (final o in widget.orders) (o.number, o.total)
      else if (detail != null)
        (detail.number, detail.total)
      else if (tracked != null)
        (tracked.orderNumber, tracked.grandTotal),
    ];
    final count = rows.length;
    final total = rows.fold<double>(0, (s, r) => s + r.$2);
    final packages = detail?.packages.length ?? tracked?.packages.length ?? 1;

    // We only reach this screen for an online order after the server confirmed the
    // payment, so an online order from checkout is paid. After a restart, ask the server.
    final cameFromOnlinePayment = widget.orders.any((o) => o.needsOnlinePayment);
    final paid = cameFromOnlinePayment || detail?.paymentStatus == 'paid' || tracked?.paymentStatus == 'paid';
    final cod = detail?.paymentMethod == 'cash_on_delivery' || tracked?.paymentMethod == 'cash_on_delivery';
    final delivery = widget.orders.isNotEmpty ? widget.orders.first.shippingTotal : (detail?.shipping ?? 0);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(Paths.home);
      },
      child: Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _burst,
                    builder: (context, _) => CustomPaint(painter: _ConfettiPainter(_burst.value)),
                  ),
                ),
              ),
              ListView(
                padding: const EdgeInsets.fromLTRB(Gap.page, 48, Gap.page, 24),
                children: [
                  Center(
                    child: SizedBox(
                      width: 132,
                      height: 132,
                      child: AnimatedBuilder(
                        animation: _check,
                        builder: (context, _) => CustomPaint(
                          painter: _CheckPainter(progress: _check.value, color: p.primary, soft: p.primarySoft),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    count > 1
                        ? context.tr('f.orders_placed', {'count': count})
                        : context.tr(paid ? 'success.paid' : 'success.placed'),
                    textAlign: TextAlign.center,
                    style: context.text.headlineMedium,
                  ).animate().fadeIn(delay: 500.ms, duration: 400.ms).slideY(begin: 0.3, curve: Motion.emphasized),
                  const SizedBox(height: 10),
                  Text(
                    [
                      if (packages > 1)
                        context.tr('success.packages', {'n': packages})
                      else
                        context.tr(paid ? 'success.paidBody' : 'success.placedBody'),
                      if (cod && !paid) context.tr('success.cashReady'),
                    ].join(' '),
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium?.copyWith(color: p.muted),
                  ).animate().fadeIn(delay: 600.ms, duration: 400.ms).slideY(begin: 0.3, curve: Motion.emphasized),
                  const SizedBox(height: 28),
                  if (rows.isNotEmpty)
                    SurfaceCard(
                      child: Column(
                        children: [
                          for (var i = 0; i < rows.length; i++) ...[
                            if (i > 0) Divider(color: p.line, height: 20),
                            Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: p.primarySoft,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: AppIcon(PhosphorIconsDuotone.package, color: p.primary, size: 20),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(context.tr('f.order', {'i': rows[i].$1}), style: context.text.titleSmall),
                                      Text(
                                        paid ? context.tr('f.payment_received') : context.tr('f.awaiting_confirmation'),
                                        style: context.text.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                if (rows[i].$2 > 0) Text(money(rows[i].$2), style: context.text.titleSmall),
                              ],
                            ),
                          ],
                          if (delivery > 0) ...[
                            Divider(color: p.line, height: 20),
                            SummaryRow(context.tr('f.delivery_included'), money(delivery)),
                          ],
                          if (total > 0 && count > 1) ...[
                            Divider(color: p.line, height: 24),
                            SummaryRow(context.tr('f.total'), money(total), emphasize: true),
                          ],
                        ],
                      ),
                    ).animate().fadeIn(delay: 700.ms, duration: 400.ms).slideY(begin: 0.12, curve: Motion.emphasized),
                  const SizedBox(height: 28),
                  if (signedIn)
                    PrimaryButton(
                      label: context.tr('f.track_my_orders'),
                      icon: PhosphorIconsBold.package,
                      onPressed: () => context.go(Paths.orders),
                    )
                  else
                    PrimaryButton(
                      label: context.tr('f.create_an_account_to_track_orders'),
                      onPressed: () => context.push(Paths.register),
                    ),
                  if (token != null && token.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SecondaryButton(
                      label: context.tr('f.track_this_order'),
                      onPressed: () => context.push(Paths.trackToken(token)),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SecondaryButton(label: context.tr('f.continue_shopping'), onPressed: () => context.go(Paths.home)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({required this.progress, required this.color, required this.soft});
  final double progress;
  final Color color;
  final Color soft;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final grow = Curves.easeOutBack.transform((progress / 0.45).clamp(0, 1));
    canvas.drawCircle(c, r * grow, Paint()..color = soft);
    canvas.drawCircle(c, r * 0.72 * grow, Paint()..color = color);

    final t = Curves.easeOutCubic.transform(((progress - 0.4) / 0.6).clamp(0, 1));
    if (t <= 0) return;
    final path = Path()
      ..moveTo(c.dx - r * 0.3, c.dy + r * 0.02)
      ..lineTo(c.dx - r * 0.08, c.dy + r * 0.24)
      ..lineTo(c.dx + r * 0.32, c.dy - r * 0.2);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * t),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.12
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress || old.color != color;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);
  final double t;

  static final _rand = math.Random(7);
  static final _pieces = List.generate(36, (i) {
    final angle = -math.pi / 2 + (_rand.nextDouble() - 0.5) * math.pi * 1.3;
    return (
      angle: angle,
      speed: 260 + _rand.nextDouble() * 260,
      spin: (_rand.nextDouble() - 0.5) * 10,
      color: [BrandColors.sail500, BrandColors.seafoam, BrandColors.tide600, const Color(0xFFF2C94C)][i % 4],
      w: 6 + _rand.nextDouble() * 6,
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (t == 0 || t == 1) return;
    final origin = Offset(size.width / 2, 48 + 66);
    final fade = (1 - t).clamp(0.0, 1.0);
    for (final p in _pieces) {
      final d = p.speed * Curves.easeOutCubic.transform(t);
      final gravity = 420 * t * t;
      final pos = origin + Offset(math.cos(p.angle) * d, math.sin(p.angle) * d + gravity);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(p.spin * t);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: p.w, height: p.w * 0.5),
          const Radius.circular(2),
        ),
        Paint()..color = p.color.withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
