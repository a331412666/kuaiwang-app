import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

/// PBKDF2-HMAC-SHA256 parameters for the startup PIN.
///
/// Only the random salt and the derived hash are stored; the PIN itself is
/// never written to source or disk in plaintext.
const int kPinIterations = 100000;
const String _kPinSaltHex = '585d8ea1588b9d3a85f6222b581998d3';
const String _kPinHashHex =
    '4bf0c5a3d8f5d3bf499cc934fa5d477ca2ff191c6df6717b32815f9f3d23683a';

/// Verifies [input] against the stored PBKDF2 hash in a background isolate.
///
/// The comparison is constant-time over the full derived key so a wrong PIN
/// never short-circuits on the first mismatching byte.
Future<bool> verifyStartupPin(String input) {
  final salt = _hexToBytes(_kPinSaltHex);
  final expected = _hexToBytes(_kPinHashHex);
  final bytes = utf8.encode(input);
  return Isolate.run(() {
    final actual = pbkdf2HmacSha256(bytes, salt, kPinIterations, expected.length);
    return _constantTimeEquals(actual, expected);
  });
}

/// Pure-Dart PBKDF2-HMAC-SHA256 (RFC 8018) used for the startup PIN.
Uint8List pbkdf2HmacSha256(
  List<int> password,
  List<int> salt,
  int iterations,
  int length,
) {
  final hmac = _HmacSha256(password);
  final blockCount = (length + 31) ~/ 32;
  final output = Uint8List(blockCount * 32);
  final input = Uint8List(salt.length + 4)..setRange(0, salt.length, salt);
  for (var block = 1; block <= blockCount; block++) {
    input[salt.length] = (block >> 24) & 0xff;
    input[salt.length + 1] = (block >> 16) & 0xff;
    input[salt.length + 2] = (block >> 8) & 0xff;
    input[salt.length + 3] = block & 0xff;
    var u = hmac.compute(input);
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.compute(u);
      for (var j = 0; j < 32; j++) {
        t[j] ^= u[j];
      }
    }
    output.setRange((block - 1) * 32, block * 32, t);
  }
  return Uint8List.sublistView(output, 0, length);
}

bool _constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

Uint8List _hexToBytes(String hex) {
  final result = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < result.length; i++) {
    result[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return result;
}

const List<int> _kSha256RoundConstants = <int>[
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
  0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
  0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
  0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

Uint32List _sha256InitialState() => Uint32List.fromList(const <int>[
  0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c,
  0x1f83d9ab, 0x5be0cd19,
]);

int _rotr(int value, int shift) =>
    ((value >> shift) | (value << (32 - shift))) & 0xffffffff;

void _compress(Uint32List state, Uint8List block, int offset, Uint32List w) {
  for (var i = 0; i < 16; i++) {
    final j = offset + i * 4;
    w[i] = ((block[j] << 24) |
            (block[j + 1] << 16) |
            (block[j + 2] << 8) |
            block[j + 3]) &
        0xffffffff;
  }
  for (var i = 16; i < 64; i++) {
    final w15 = w[i - 15];
    final w2 = w[i - 2];
    final s0 = _rotr(w15, 7) ^ _rotr(w15, 18) ^ (w15 >> 3);
    final s1 = _rotr(w2, 17) ^ _rotr(w2, 19) ^ (w2 >> 10);
    w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
  }
  var a = state[0];
  var b = state[1];
  var c = state[2];
  var d = state[3];
  var e = state[4];
  var f = state[5];
  var g = state[6];
  var h = state[7];
  for (var i = 0; i < 64; i++) {
    final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
    final ch = (e & f) ^ ((~e & 0xffffffff) & g);
    final t1 = (h + s1 + ch + _kSha256RoundConstants[i] + w[i]) & 0xffffffff;
    final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
    final maj = (a & b) ^ (a & c) ^ (b & c);
    final t2 = (s0 + maj) & 0xffffffff;
    h = g;
    g = f;
    f = e;
    e = (d + t1) & 0xffffffff;
    d = c;
    c = b;
    b = a;
    a = (t1 + t2) & 0xffffffff;
  }
  state[0] = (state[0] + a) & 0xffffffff;
  state[1] = (state[1] + b) & 0xffffffff;
  state[2] = (state[2] + c) & 0xffffffff;
  state[3] = (state[3] + d) & 0xffffffff;
  state[4] = (state[4] + e) & 0xffffffff;
  state[5] = (state[5] + f) & 0xffffffff;
  state[6] = (state[6] + g) & 0xffffffff;
  state[7] = (state[7] + h) & 0xffffffff;
}

/// Finishes SHA-256 whose state already absorbed [prefixBits] (a whole
/// number of 512-bit blocks) and produces the 32-byte digest.
Uint8List _finishHash(Uint32List prefixState, int prefixBits, Uint8List message) {
  final state = Uint32List.fromList(prefixState);
  final w = Uint32List(64);
  var processed = 0;
  while (message.length - processed >= 64) {
    _compress(state, message, processed, w);
    processed += 64;
  }
  final remaining = message.length - processed;
  final tail = Uint8List(64);
  tail.setRange(0, remaining, message, processed);
  tail[remaining] = 0x80;
  if (remaining >= 56) {
    _compress(state, tail, 0, w);
    tail.fillRange(0, 64, 0);
  }
  final totalBits = prefixBits + message.length * 8;
  tail[56] = (totalBits >> 56) & 0xff;
  tail[57] = (totalBits >> 48) & 0xff;
  tail[58] = (totalBits >> 40) & 0xff;
  tail[59] = (totalBits >> 32) & 0xff;
  tail[60] = (totalBits >> 24) & 0xff;
  tail[61] = (totalBits >> 16) & 0xff;
  tail[62] = (totalBits >> 8) & 0xff;
  tail[63] = totalBits & 0xff;
  _compress(state, tail, 0, w);
  final digest = Uint8List(32);
  for (var i = 0; i < 8; i++) {
    final word = state[i];
    digest[i * 4] = (word >> 24) & 0xff;
    digest[i * 4 + 1] = (word >> 16) & 0xff;
    digest[i * 4 + 2] = (word >> 8) & 0xff;
    digest[i * 4 + 3] = word & 0xff;
  }
  return digest;
}

class _HmacSha256 {
  _HmacSha256(List<int> key) {
    final normalized = key.length > 64 ? _sha256Digest(key) : key;
    final keyBlock = Uint8List(64)..setRange(0, normalized.length, normalized);
    final innerPad = Uint8List(64);
    final outerPad = Uint8List(64);
    for (var i = 0; i < 64; i++) {
      innerPad[i] = keyBlock[i] ^ 0x36;
      outerPad[i] = keyBlock[i] ^ 0x5c;
    }
    _innerState = _sha256InitialState();
    _compress(_innerState, innerPad, 0, Uint32List(64));
    _outerState = _sha256InitialState();
    _compress(_outerState, outerPad, 0, Uint32List(64));
  }

  late final Uint32List _innerState;
  late final Uint32List _outerState;

  Uint8List compute(Uint8List message) {
    final inner = _finishHash(_innerState, 512, message);
    return _finishHash(_outerState, 512, inner);
  }
}

Uint8List _sha256Digest(List<int> message) {
  final bytes = message is Uint8List ? message : Uint8List.fromList(message);
  return _finishHash(_sha256InitialState(), 0, bytes);
}
