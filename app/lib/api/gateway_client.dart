import 'dart:math' as math;

/// Returns the signed-in user's Privy access token, or null when there is
/// none. The Gateway has no anonymous routes, so every request needs one.
typedef TokenSource = Future<String?> Function();

/// A failed Gateway call. [error] is the contract's machine-readable token
/// (`{error, detail}`); failures that never reached the Gateway use the
/// client-side tokens `no_token`, `timeout` and `network`, with [status] 0.
class GatewayException implements Exception {
  const GatewayException(this.status, this.error, [this.detail]);

  final int status;
  final String error;
  final String? detail;

  @override
  String toString() =>
      'GatewayException($status $error${detail == null ? '' : ': $detail'})';
}

final _random = math.Random.secure();

/// A random version-4 UUID, the form `Idempotency-Key` takes. Keep the key
/// of a write that may be retried and pass it back on the retry.
String newIdempotencyKey() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}
