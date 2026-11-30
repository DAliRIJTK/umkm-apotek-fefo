import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:umkm_app/domain/models.dart';

class Crc32Digest {
  static const String genesisCrc32 = '00000000';
  static final List<int> _table = _buildTable();

  static List<int> _buildTable() {
    final t = List<int>.filled(256, 0);
    for (var i = 0; i < 256; i++) {
      var c = i;
      for (var bit = 0; bit < 8; bit++) {
        c = (c & 1) != 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
      }
      t[i] = c & 0xFFFFFFFF;
    }
    return t;
  }

  static int computeInt(String input) {
    final bytes = utf8.encode(input);
    var crc = 0xFFFFFFFF;
    for (final b in bytes) {
      crc = _table[(crc ^ b) & 0xFF] ^ (crc >>> 8);
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  static String computeHex(String input) =>
      computeInt(input).toRadixString(16).toUpperCase().padLeft(8, '0');

  static StockJournalEntry sealEntry({
    required int seq,
    required String entryId,
    required JournalActionType actionType,
    String? drugId,
    String? batchId,
    required int deltaQtyBase,
    required AuthRole actorRole,
    required String actorName,
    required String referenceId,
    required String note,
    required DateTime occurredAt,
    required String prevCrc32,
  }) {
    final draft = StockJournalEntry(
      seq: seq,
      entryId: entryId,
      actionType: actionType,
      drugId: drugId,
      batchId: batchId,
      deltaQtyBase: deltaQtyBase,
      actorRole: actorRole,
      actorName: actorName,
      referenceId: referenceId,
      note: note,
      occurredAt: occurredAt,
      prevCrc32: prevCrc32,
      crc32: '',
    );
    final digest = computeHex(draft.canonicalPayload());
    return StockJournalEntry(
      seq: seq,
      entryId: entryId,
      actionType: actionType,
      drugId: drugId,
      batchId: batchId,
      deltaQtyBase: deltaQtyBase,
      actorRole: actorRole,
      actorName: actorName,
      referenceId: referenceId,
      note: note,
      occurredAt: occurredAt,
      prevCrc32: prevCrc32,
      crc32: digest,
    );
  }

  static JournalIntegrityResult verifyEntries(List<StockJournalEntry> entries) {
    var expectedPrev = genesisCrc32;
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final expectedSeq = i + 1;
      if (entry.seq != expectedSeq) {
        return JournalIntegrityResult(
          isValid: false,
          totalEntries: entries.length,
          brokenAtSeq: entry.seq,
          reason: 'Urutan jurnal terputus di seq #${entry.seq} (seharusnya #$expectedSeq).',
        );
      }
      if (entry.prevCrc32 != expectedPrev) {
        return JournalIntegrityResult(
          isValid: false,
          totalEntries: entries.length,
          brokenAtSeq: entry.seq,
          reason: 'Rantai prevCrc32 tidak cocok pada seq #${entry.seq}.',
        );
      }
      final recomputed = computeHex(entry.canonicalPayload());
      if (recomputed != entry.crc32) {
        return JournalIntegrityResult(
          isValid: false,
          totalEntries: entries.length,
          brokenAtSeq: entry.seq,
          reason: 'Checksum CRC32 rusak / dimodifikasi pada seq #${entry.seq}.',
        );
      }
      expectedPrev = entry.crc32;
    }
    return JournalIntegrityResult(
      isValid: true,
      totalEntries: entries.length,
      reason: 'Seluruh ${entries.length} entri jurnal terverifikasi utuh.',
    );
  }
}

class PinSecurityService {
  static const int defaultIterations = 12000;
  static const int _keyLengthBytes = 32;

  static bool isValidPinFormat(String pin) =>
      RegExp(r'^\d{4,8}$').hasMatch(pin.trim());

  static String generateSaltHex([int byteLength = 16]) {
    final rng = Random.secure();
    final bytes = Uint8List(byteLength);
    for (var i = 0; i < byteLength; i++) {
      bytes[i] = rng.nextInt(256);
    }
    return _bytesToHex(bytes);
  }

  static String hashPin(
    String pin,
    String saltHex, {
    int iterations = defaultIterations,
  }) {
    final pinBytes = utf8.encode(pin.trim());
    final saltBytes = _hexToBytes(saltHex);
    final derived = _pbkdf2HmacSha256(
      pinBytes,
      saltBytes,
      iterations,
      _keyLengthBytes,
    );
    return _bytesToHex(derived);
  }

  static bool verifyPin(
    String candidatePin,
    String saltHex,
    String expectedHashHex, {
    int iterations = defaultIterations,
  }) {
    if (!isValidPinFormat(candidatePin)) return false;
    final candidateHash = hashPin(candidatePin, saltHex, iterations: iterations);
    return constantTimeEquals(candidateHash, expectedHashHex);
  }

  static bool constantTimeEquals(String a, String b) {
    final aBytes = utf8.encode(a);
    final bBytes = utf8.encode(b);
    var diff = aBytes.length ^ bBytes.length;
    final maxLen = aBytes.length > bBytes.length ? aBytes.length : bBytes.length;
    for (var i = 0; i < maxLen; i++) {
      final av = i < aBytes.length ? aBytes[i] : 0;
      final bv = i < bBytes.length ? bBytes[i] : 0;
      diff |= av ^ bv;
    }
    return diff == 0;
  }

  static String sha256Hex(String input) =>
      _bytesToHex(_sha256(Uint8List.fromList(utf8.encode(input))));

  static Uint8List _pbkdf2HmacSha256(
    List<int> password,
    List<int> salt,
    int iterations,
    int dkLen,
  ) {
    const hLen = 32;
    final blockCount = (dkLen + hLen - 1) ~/ hLen;
    final output = Uint8List(blockCount * hLen);
    var offset = 0;

    for (var blockIndex = 1; blockIndex <= blockCount; blockIndex++) {
      final blockSalt = Uint8List(salt.length + 4)
        ..setRange(0, salt.length, salt);
      blockSalt[salt.length] = (blockIndex >> 24) & 0xFF;
      blockSalt[salt.length + 1] = (blockIndex >> 16) & 0xFF;
      blockSalt[salt.length + 2] = (blockIndex >> 8) & 0xFF;
      blockSalt[salt.length + 3] = blockIndex & 0xFF;

      var u = _hmacSha256(password, blockSalt);
      final t = Uint8List.fromList(u);
      for (var iter = 1; iter < iterations; iter++) {
        u = _hmacSha256(password, u);
        for (var j = 0; j < hLen; j++) {
          t[j] ^= u[j];
        }
      }
      output.setRange(offset, offset + hLen, t);
      offset += hLen;
    }

    return Uint8List.sublistView(output, 0, dkLen);
  }

  static Uint8List _hmacSha256(List<int> key, List<int> message) {
    const blockSize = 64;
    var normalizedKey = Uint8List.fromList(key);
    if (normalizedKey.length > blockSize) {
      normalizedKey = _sha256(normalizedKey);
    }
    final keyPad = Uint8List(blockSize)..setRange(0, normalizedKey.length, normalizedKey);
    final iPad = Uint8List(blockSize);
    final oPad = Uint8List(blockSize);
    for (var i = 0; i < blockSize; i++) {
      iPad[i] = keyPad[i] ^ 0x36;
      oPad[i] = keyPad[i] ^ 0x5C;
    }

    final innerInput = Uint8List(blockSize + message.length)
      ..setRange(0, blockSize, iPad)
      ..setRange(blockSize, blockSize + message.length, message);
    final innerHash = _sha256(innerInput);

    final outerInput = Uint8List(blockSize + innerHash.length)
      ..setRange(0, blockSize, oPad)
      ..setRange(blockSize, blockSize + innerHash.length, innerHash);
    return _sha256(outerInput);
  }

  static const List<int> _k = [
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

  static int _rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xFFFFFFFF;

  static Uint8List _sha256(Uint8List data) {
    final bitLen = data.length * 8;
    final padLen = ((data.length + 9 + 63) ~/ 64) * 64;
    final padded = Uint8List(padLen)..setRange(0, data.length, data);
    padded[data.length] = 0x80;
    for (var i = 0; i < 8; i++) {
      padded[padLen - 1 - i] = (bitLen >> (i * 8)) & 0xFF;
    }

    var h0 = 0x6a09e667;
    var h1 = 0xbb67ae85;
    var h2 = 0x3c6ef372;
    var h3 = 0xa54ff53a;
    var h4 = 0x510e527f;
    var h5 = 0x9b05688c;
    var h6 = 0x1f83d9ab;
    var h7 = 0x5be0cd19;

    final w = List<int>.filled(64, 0);
    for (var chunk = 0; chunk < padLen; chunk += 64) {
      for (var i = 0; i < 16; i++) {
        final idx = chunk + i * 4;
        w[i] = ((padded[idx] << 24) |
                (padded[idx + 1] << 16) |
                (padded[idx + 2] << 8) |
                padded[idx + 3]) &
            0xFFFFFFFF;
      }
      for (var i = 16; i < 64; i++) {
        final s0 = _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 = _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xFFFFFFFF;
      }

      var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (var i = 0; i < 64; i++) {
        final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xFFFFFFFF) & g);
        final temp1 = (h + s1 + ch + _k[i] + w[i]) & 0xFFFFFFFF;
        final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xFFFFFFFF;

        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xFFFFFFFF;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xFFFFFFFF;
      }

      h0 = (h0 + a) & 0xFFFFFFFF;
      h1 = (h1 + b) & 0xFFFFFFFF;
      h2 = (h2 + c) & 0xFFFFFFFF;
      h3 = (h3 + d) & 0xFFFFFFFF;
      h4 = (h4 + e) & 0xFFFFFFFF;
      h5 = (h5 + f) & 0xFFFFFFFF;
      h6 = (h6 + g) & 0xFFFFFFFF;
      h7 = (h7 + h) & 0xFFFFFFFF;
    }

    final out = Uint8List(32);
    final words = [h0, h1, h2, h3, h4, h5, h6, h7];
    for (var i = 0; i < 8; i++) {
      out[i * 4] = (words[i] >> 24) & 0xFF;
      out[i * 4 + 1] = (words[i] >> 16) & 0xFF;
      out[i * 4 + 2] = (words[i] >> 8) & 0xFF;
      out[i * 4 + 3] = words[i] & 0xFF;
    }
    return out;
  }

  static String _bytesToHex(Uint8List bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static Uint8List _hexToBytes(String hex) {
    final clean = hex.trim();
    final out = Uint8List(clean.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }
}

class PinRateLimiter {
  final int maxAttempts;
  final Duration lockoutDuration;

  int _failedAttempts = 0;
  DateTime? _lockedUntil;

  PinRateLimiter({
    this.maxAttempts = 5,
    this.lockoutDuration = const Duration(seconds: 60),
  });

  int get failedAttempts => _failedAttempts;
  DateTime? get lockedUntil => _lockedUntil;

  void hydrate({required int failedAttempts, DateTime? lockedUntil}) {
    _failedAttempts = failedAttempts;
    _lockedUntil = lockedUntil;
  }

  bool isLocked(DateTime now) {
    if (_lockedUntil == null) return false;
    if (!now.isBefore(_lockedUntil!)) {
      _lockedUntil = null;
      _failedAttempts = 0;
      return false;
    }
    return true;
  }

  int remainingLockSeconds(DateTime now) {
    if (!isLocked(now)) return 0;
    final secs = _lockedUntil!.difference(now).inSeconds;
    return secs <= 0 ? 1 : secs;
  }

  void ensureNotLocked(DateTime now) {
    if (isLocked(now)) {
      throw DomainException(
        'Terlalu banyak percobaan PIN salah. Coba lagi dalam ${remainingLockSeconds(now)} detik.',
      );
    }
  }

  void recordFailure(DateTime now) {
    _failedAttempts += 1;
    if (_failedAttempts >= maxAttempts) {
      final multiplier = 1 << (_failedAttempts - maxAttempts).clamp(0, 4);
      _lockedUntil = now.add(lockoutDuration * multiplier);
    }
  }

  void reset() {
    _failedAttempts = 0;
    _lockedUntil = null;
  }
}
