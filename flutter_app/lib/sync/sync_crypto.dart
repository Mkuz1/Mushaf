import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'sync_words.dart';

/// Six words chosen at random make a sync code. The same code on two devices opens the same mailbox: its address
/// and its encryption key both come from the code, on the device, so the server never sees the code or the data.
const syncCodeLength = 6;

/// A new code: six words picked with the system's secure random source (about 62 bits).
String newSyncCode() {
  final r = Random.secure();
  return List.generate(syncCodeLength, (_) => syncWords[r.nextInt(syncWords.length)]).join(' ');
}

/// The code as typed (any case, spaces, dashes or new lines between words) in its one canonical form, or null when
/// it is not six words from the list.
String? normalizeSyncCode(String typed) {
  final words = typed.toLowerCase().split(RegExp('[^a-z]+')).where((w) => w.isNotEmpty).toList();
  if (words.length != syncCodeLength || !words.every(_known.contains)) return null;
  return words.join(' ');
}

final _known = syncWords.toSet();

/// The mailbox address and the key that a code opens.
class SyncKeys {
  /// 64 hex characters: the only thing the server learns, and nothing can be worked back from it.
  final String mailbox;
  final SecretKey _key;
  SyncKeys._(this.mailbox, this._key);

  static final _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  static final _salt = utf8.encode('mushaf-sync-v1');
  static final _aes = AesGcm.with256bits();

  /// Derives both from a normalized code (HKDF-SHA256, one output for the address and one for the key).
  static Future<SyncKeys> of(String code) async {
    final secret = SecretKey(utf8.encode(code));
    Future<List<int>> derive(String info) async =>
        (await _hkdf.deriveKey(secretKey: secret, nonce: _salt, info: utf8.encode(info))).extractBytes();
    final address = await derive('mailbox');
    final key = await derive('key');
    return SyncKeys._(address.map((b) => b.toRadixString(16).padLeft(2, '0')).join(), SecretKey(key));
  }

  /// Encrypts with AES-256-GCM: format byte 1, then the 12-byte nonce, the ciphertext and the 16-byte tag.
  Future<Uint8List> seal(List<int> plain) async {
    final box = await _aes.encrypt(plain, secretKey: _key, aad: utf8.encode(mailbox));
    return Uint8List.fromList([1, ...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  /// Decrypts what [seal] made with the same code; throws when the data was changed or the code differs.
  Future<List<int>> open(List<int> sealed) async {
    if (sealed.length < 1 + 12 + 16 || sealed[0] != 1) throw const FormatException('unknown sync data');
    final box = SecretBox(sealed.sublist(13, sealed.length - 16),
        nonce: sealed.sublist(1, 13), mac: Mac(sealed.sublist(sealed.length - 16)));
    return _aes.decrypt(box, secretKey: _key, aad: utf8.encode(mailbox));
  }
}
