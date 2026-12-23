import '../crypto/edition_keyring.dart';
import '../crypto/encoding.dart';
import 'number_text.dart';

/// Writes `trusted_keys.g.dart`.
String emitTrustedKeys(EditionKeyring keyring) {
  final keys = [
    for (final MapEntry(key: id, value: key) in keyring.trustedKeys.entries)
      "  '$id': '${encodeStandardBase64(key)}',\n",
  ].join();
  return '// $generatedNotice\n'
      '// Source: config/edition_keys.json\n'
      '\n'
      '/// The public keys that may sign an edition, in standard base64 by key '
      'id.\n'
      '///\n'
      '/// It is empty while the key file still holds marked placeholders. '
      'Nothing can\n'
      '/// be verified until the owner supplies the real public keys.\n'
      'const trustedEditionKeysBase64 = <String, String>'
      '${keys.isEmpty ? '{}' : '{\n$keys}'};\n';
}
