/// What the server says about a gateway payment, after polling.
enum PaymentVerdict {
  /// `/payments/status` reported `paid`.
  paid,

  /// `failed` or `refunded`: the order was released, nothing was charged.
  failed,

  /// Still `pending`, or the status could not be fetched (offline, 5xx). We do
  /// NOT know, so the UI must neither claim "not charged" nor let the person
  /// place the order a second time.
  unknown,
}

Duration _defaultDelay(int attempt) => Duration(seconds: attempt + 1); // 1s, 2s, 3s, ...

/// Polls [fetchStatus] (the server's payment status string) up to [attempts]
/// times with a growing delay. Pure logic with an injectable clock so it can be
/// tested without waiting: pass `delayFor: (_) => Duration.zero`.
///
/// [isCancelled] lets a disposed screen stop the loop early.
Future<PaymentVerdict> pollPaymentStatus(
  Future<String> Function() fetchStatus, {
  int attempts = 6,
  Duration Function(int attempt) delayFor = _defaultDelay,
  bool Function()? isCancelled,
}) async {
  for (var i = 0; i < attempts; i++) {
    try {
      final status = await fetchStatus();
      if (status == 'paid') return PaymentVerdict.paid;
      if (status == 'failed' || status == 'refunded') return PaymentVerdict.failed;
    } catch (_) {
      // offline / 5xx: "don't know yet", keep trying
    }
    if (i < attempts - 1) await Future<void>.delayed(delayFor(i));
    if (isCancelled?.call() ?? false) return PaymentVerdict.unknown;
  }
  return PaymentVerdict.unknown;
}
