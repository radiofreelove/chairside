/// SHA-512 (FIPS 180-4) in plain Dart, for checking edition signatures.
///
/// This package depends on nothing outside the Dart SDK, and the SDK has no
/// hash functions. Every 64-bit word is held as two 32-bit halves, masked,
/// with unsigned shifts, so the result is the same when the Editor compiles
/// this to JavaScript. Tests check it against the NIST example vectors.
library;

import 'dart:typed_data';

/// The 80 round constants, each as a high and a low 32-bit half.
const _k = <int>[
  0x428a2f98, 0xd728ae22, 0x71374491, 0x23ef65cd, 0xb5c0fbcf, 0xec4d3b2f, //
  0xe9b5dba5, 0x8189dbbc, 0x3956c25b, 0xf348b538, 0x59f111f1, 0xb605d019,
  0x923f82a4, 0xaf194f9b, 0xab1c5ed5, 0xda6d8118, 0xd807aa98, 0xa3030242,
  0x12835b01, 0x45706fbe, 0x243185be, 0x4ee4b28c, 0x550c7dc3, 0xd5ffb4e2,
  0x72be5d74, 0xf27b896f, 0x80deb1fe, 0x3b1696b1, 0x9bdc06a7, 0x25c71235,
  0xc19bf174, 0xcf692694, 0xe49b69c1, 0x9ef14ad2, 0xefbe4786, 0x384f25e3,
  0x0fc19dc6, 0x8b8cd5b5, 0x240ca1cc, 0x77ac9c65, 0x2de92c6f, 0x592b0275,
  0x4a7484aa, 0x6ea6e483, 0x5cb0a9dc, 0xbd41fbd4, 0x76f988da, 0x831153b5,
  0x983e5152, 0xee66dfab, 0xa831c66d, 0x2db43210, 0xb00327c8, 0x98fb213f,
  0xbf597fc7, 0xbeef0ee4, 0xc6e00bf3, 0x3da88fc2, 0xd5a79147, 0x930aa725,
  0x06ca6351, 0xe003826f, 0x14292967, 0x0a0e6e70, 0x27b70a85, 0x46d22ffc,
  0x2e1b2138, 0x5c26c926, 0x4d2c6dfc, 0x5ac42aed, 0x53380d13, 0x9d95b3df,
  0x650a7354, 0x8baf63de, 0x766a0abb, 0x3c77b2a8, 0x81c2c92e, 0x47edaee6,
  0x92722c85, 0x1482353b, 0xa2bfe8a1, 0x4cf10364, 0xa81a664b, 0xbc423001,
  0xc24b8b70, 0xd0f89791, 0xc76c51a3, 0x0654be30, 0xd192e819, 0xd6ef5218,
  0xd6990624, 0x5565a910, 0xf40e3585, 0x5771202a, 0x106aa070, 0x32bbd1b8,
  0x19a4c116, 0xb8d2d0c8, 0x1e376c08, 0x5141ab53, 0x2748774c, 0xdf8eeb99,
  0x34b0bcb5, 0xe19b48a8, 0x391c0cb3, 0xc5c95a63, 0x4ed8aa4a, 0xe3418acb,
  0x5b9cca4f, 0x7763e373, 0x682e6ff3, 0xd6b2b8a3, 0x748f82ee, 0x5defb2fc,
  0x78a5636f, 0x43172f60, 0x84c87814, 0xa1f0ab72, 0x8cc70208, 0x1a6439ec,
  0x90befffa, 0x23631e28, 0xa4506ceb, 0xde82bde9, 0xbef9a3f7, 0xb2c67915,
  0xc67178f2, 0xe372532b, 0xca273ece, 0xea26619c, 0xd186b8c7, 0x21c0c207,
  0xeada7dd6, 0xcde0eb1e, 0xf57d4f7f, 0xee6ed178, 0x06f067aa, 0x72176fba,
  0x0a637dc5, 0xa2c898a6, 0x113f9804, 0xbef90dae, 0x1b710b35, 0x131c471b,
  0x28db77f5, 0x23047d84, 0x32caab7b, 0x40c72493, 0x3c9ebe0a, 0x15c9bebc,
  0x431d67c4, 0x9c100d4c, 0x4cc5d4be, 0xcb3e42b6, 0x597f299c, 0xfc657e2a,
  0x5fcb6fab, 0x3ad6faec, 0x6c44198c, 0x4a475817,
];

/// The initial hash value, as high and low halves.
const _initial = <int>[
  0x6a09e667, 0xf3bcc908, 0xbb67ae85, 0x84caa73b, 0x3c6ef372, 0xfe94f82b, //
  0xa54ff53a, 0x5f1d36f1, 0x510e527f, 0xade682d1, 0x9b05688c, 0x2b3e6c1f,
  0x1f83d9ab, 0xfb41bd6b, 0x5be0cd19, 0x137e2179,
];

const _mask = 0xFFFFFFFF;
const _two32 = 0x100000000;

/// The SHA-512 digest of [bytes]: 64 bytes.
Uint8List sha512(List<int> bytes) {
  final length = bytes.length;
  final padded = Uint8List(((length + 16) ~/ 128 + 1) * 128)
    ..setRange(0, length, bytes);
  padded[length] = 0x80;
  final data = ByteData.sublistView(padded);
  final bitLength = length * 8;
  data
    ..setUint32(padded.length - 8, bitLength ~/ _two32)
    ..setUint32(padded.length - 4, bitLength & _mask);

  final hash = List<int>.of(_initial);
  // The message schedule: 80 words, high half at 2t and low half at 2t + 1.
  final w = List<int>.filled(160, 0);
  final v = List<int>.filled(16, 0);

  for (var block = 0; block < padded.length; block += 128) {
    for (var t = 0; t < 32; t++) {
      w[t] = data.getUint32(block + t * 4);
    }
    for (var t = 16; t < 80; t++) {
      final s1 = _smallSigma1(w[2 * t - 4], w[2 * t - 3]);
      final s0 = _smallSigma0(w[2 * t - 30], w[2 * t - 29]);
      _sum(w, 2 * t, [
        s1.$1, s1.$2, //
        w[2 * t - 14], w[2 * t - 13],
        s0.$1, s0.$2,
        w[2 * t - 32], w[2 * t - 31],
      ]);
    }

    v.setAll(0, hash);
    for (var t = 0; t < 80; t++) {
      final (ah, al) = (v[0], v[1]);
      final (bh, bl) = (v[2], v[3]);
      final (ch, cl) = (v[4], v[5]);
      final (dh, dl) = (v[6], v[7]);
      final (eh, el) = (v[8], v[9]);
      final (fh, fl) = (v[10], v[11]);
      final (gh, gl) = (v[12], v[13]);
      final (hh, hl) = (v[14], v[15]);

      final bigSigma1 = _bigSigma1(eh, el);
      final chooseH = (eh & fh) ^ ((~eh & _mask) & gh);
      final chooseL = (el & fl) ^ ((~el & _mask) & gl);
      final t1 = List<int>.filled(2, 0);
      _sum(t1, 0, [
        hh, hl, //
        bigSigma1.$1, bigSigma1.$2,
        chooseH, chooseL,
        _k[2 * t], _k[2 * t + 1],
        w[2 * t], w[2 * t + 1],
      ]);
      final bigSigma0 = _bigSigma0(ah, al);
      final majorityH = (ah & bh) ^ (ah & ch) ^ (bh & ch);
      final majorityL = (al & bl) ^ (al & cl) ^ (bl & cl);
      final t2 = List<int>.filled(2, 0);
      _sum(t2, 0, [bigSigma0.$1, bigSigma0.$2, majorityH, majorityL]);

      v.setRange(8, 16, v.sublist(6, 14));
      _sum(v, 8, [dh, dl, t1[0], t1[1]]);
      v.setRange(2, 8, v.sublist(0, 6));
      _sum(v, 0, [t1[0], t1[1], t2[0], t2[1]]);
    }
    for (var i = 0; i < 16; i += 2) {
      _sum(hash, i, [hash[i], hash[i + 1], v[i], v[i + 1]]);
    }
  }

  final out = ByteData(64);
  for (var i = 0; i < 16; i++) {
    out.setUint32(i * 4, hash[i]);
  }
  return out.buffer.asUint8List();
}

/// Adds the 64-bit words in [halves] (high, low, high, low, ...) modulo
/// 2^64 and writes the result to [target] at [at] and [at] + 1.
void _sum(List<int> target, int at, List<int> halves) {
  var high = 0;
  var low = 0;
  for (var i = 0; i < halves.length; i += 2) {
    high += halves[i];
    low += halves[i + 1];
  }
  high += low ~/ _two32;
  target[at] = high & _mask;
  target[at + 1] = low & _mask;
}

/// Rotates the 64-bit word (high, low) right by [n], 0 < n < 64, n != 32.
(int, int) _rotr(int high, int low, int n) {
  if (n > 32) {
    return _rotr(low, high, n - 32);
  }
  return (
    ((high >>> n) | (low << (32 - n))) & _mask,
    ((low >>> n) | (high << (32 - n))) & _mask,
  );
}

/// Shifts the 64-bit word (high, low) right by [n], 0 < n < 32.
(int, int) _shr(int high, int low, int n) =>
    (high >>> n, ((low >>> n) | (high << (32 - n))) & _mask);

(int, int) _xor3((int, int) a, (int, int) b, (int, int) c) =>
    (a.$1 ^ b.$1 ^ c.$1, a.$2 ^ b.$2 ^ c.$2);

(int, int) _bigSigma0(int h, int l) =>
    _xor3(_rotr(h, l, 28), _rotr(h, l, 34), _rotr(h, l, 39));

(int, int) _bigSigma1(int h, int l) =>
    _xor3(_rotr(h, l, 14), _rotr(h, l, 18), _rotr(h, l, 41));

(int, int) _smallSigma0(int h, int l) =>
    _xor3(_rotr(h, l, 1), _rotr(h, l, 8), _shr(h, l, 7));

(int, int) _smallSigma1(int h, int l) =>
    _xor3(_rotr(h, l, 19), _rotr(h, l, 61), _shr(h, l, 6));
