/// Ed25519 signature verification (RFC 8032, section 5.1.7) in plain Dart.
///
/// Only verification lives here. It works on public data (the edition, its
/// signature and a public key compiled into the app), so it needs no
/// protection against timing. Signing happens in the publish job with
/// OpenSSL, never in this package.
///
/// Arithmetic uses [BigInt], which behaves the same in the app and when the
/// Editor compiles this to JavaScript. Tests check it against the RFC 8032
/// test vectors, signatures made by OpenSSL, and malformed inputs.
library;

import 'sha512.dart';

/// The field prime, 2^255 - 19.
final BigInt _p = (BigInt.one << 255) - BigInt.from(19);

/// The order of the base point, 2^252 + 27742317777372353535851937790883648493.
final BigInt _l =
    (BigInt.one << 252) +
    BigInt.parse('27742317777372353535851937790883648493');

/// The curve constant d = -121665 / 121666.
final BigInt _d =
    (-BigInt.from(121665) * BigInt.from(121666).modInverse(_p)) % _p;

/// A square root of -1 modulo p: 2^((p - 1) / 4).
final BigInt _sqrtMinusOne = BigInt.two.modPow((_p - BigInt.one) >> 2, _p);

/// The base point B.
final _Point _base = _Point.affine(
  BigInt.parse(
    '15112221349535400772501151409588531511454012693041857206046113283949847762202',
  ),
  BigInt.parse(
    '46316835694926478169428394003475163141307993866256225615783033603165251855960',
  ),
);

/// Length of a public key in bytes.
const int ed25519PublicKeyBytes = 32;

/// Length of a signature in bytes.
const int ed25519SignatureBytes = 64;

/// Whether [signature] is a valid Ed25519 signature by [publicKey] over
/// [message].
///
/// Returns false, never throws, for a key or signature of the wrong length,
/// a key or R that is not a point on the curve, a non-canonical encoding,
/// and an S at or above the group order (which rules out the classic
/// malleable variant of a good signature).
bool ed25519Verify({
  required List<int> publicKey,
  required List<int> message,
  required List<int> signature,
}) {
  if (publicKey.length != ed25519PublicKeyBytes ||
      signature.length != ed25519SignatureBytes) {
    return false;
  }
  final a = _Point.decode(publicKey);
  if (a == null) {
    return false;
  }
  final rBytes = signature.sublist(0, 32);
  final r = _Point.decode(rBytes);
  if (r == null) {
    return false;
  }
  final s = _littleEndian(signature.sublist(32, 64));
  if (s >= _l) {
    return false;
  }
  final h = _littleEndian(sha512([...rBytes, ...publicKey, ...message])) % _l;
  final left = _base.multiply(s);
  final right = r.add(a.multiply(h));
  return left.sameAs(right);
}

BigInt _littleEndian(List<int> bytes) {
  var value = BigInt.zero;
  for (var i = bytes.length - 1; i >= 0; i--) {
    value = (value << 8) | BigInt.from(bytes[i]);
  }
  return value;
}

/// A point on edwards25519 in extended coordinates (X : Y : Z : T), with
/// x = X / Z, y = Y / Z and x * y = T / Z.
final class _Point {
  const _Point(this.x, this.y, this.z, this.t);

  factory _Point.affine(BigInt x, BigInt y) =>
      _Point(x, y, BigInt.one, (x * y) % _p);

  /// The identity element.
  static final _Point zero = _Point(
    BigInt.zero,
    BigInt.one,
    BigInt.one,
    BigInt.zero,
  );

  final BigInt x;
  final BigInt y;
  final BigInt z;
  final BigInt t;

  /// Decodes a 32-byte point (RFC 8032, section 5.1.3), or returns null when
  /// the bytes are not a canonical encoding of a point on the curve.
  static _Point? decode(List<int> bytes) {
    if (bytes.length != 32) {
      return null;
    }
    final copy = [...bytes];
    final xSign = copy[31] >> 7;
    copy[31] &= 0x7f;
    final y = _littleEndian(copy);
    if (y >= _p) {
      return null;
    }
    final y2 = (y * y) % _p;
    final u = (y2 - BigInt.one) % _p;
    final v = (_d * y2 + BigInt.one) % _p;
    final v3 = (v * v % _p) * v % _p;
    final v7 = (v3 * v3 % _p) * v % _p;
    var x =
        (u * v3 % _p) *
        (u * v7 % _p).modPow((_p - BigInt.from(5)) >> 3, _p) %
        _p;
    final vx2 = (v * x % _p) * x % _p;
    if (vx2 == u) {
      // x is a square root.
    } else if (vx2 == (-u) % _p) {
      x = (x * _sqrtMinusOne) % _p;
    } else {
      return null;
    }
    if (x == BigInt.zero && xSign == 1) {
      return null;
    }
    if (x.isOdd != (xSign == 1)) {
      x = _p - x;
    }
    return _Point.affine(x, y);
  }

  /// Point addition (RFC 8032, section 5.1.4). The formula is complete on
  /// this curve, so it also doubles a point.
  _Point add(_Point other) {
    final a = ((y - x) * (other.y - other.x)) % _p;
    final b = ((y + x) * (other.y + other.x)) % _p;
    final c = (t * BigInt.two * _d % _p) * other.t % _p;
    final d = (z * BigInt.two * other.z) % _p;
    final e = (b - a) % _p;
    final f = (d - c) % _p;
    final g = (d + c) % _p;
    final h = (b + a) % _p;
    return _Point(e * f % _p, g * h % _p, f * g % _p, e * h % _p);
  }

  /// [scalar] times this point, by double and add from the top bit.
  _Point multiply(BigInt scalar) {
    var result = zero;
    for (var bit = scalar.bitLength - 1; bit >= 0; bit--) {
      result = result.add(result);
      if ((scalar >> bit).isOdd) {
        result = result.add(this);
      }
    }
    return result;
  }

  /// Whether this and [other] are the same point.
  bool sameAs(_Point other) =>
      (x * other.z - other.x * z) % _p == BigInt.zero &&
      (y * other.z - other.y * z) % _p == BigInt.zero;
}
