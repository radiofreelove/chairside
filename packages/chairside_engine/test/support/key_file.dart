import 'dart:convert';
import 'dart:typed_data';

/// The id of the key that signs editions in tests.
const signingKeyId = '2027-01';

/// The text of `config/edition_keys.json` once apps trust [publicKey].
///
/// The slot for the next key is still empty, as it is before the owner made
/// one.
String keyFileFor(List<int> publicKey) => jsonEncode({
  'format': 'chairside.edition-keys',
  'version': 1,
  'active_key_id': signingKeyId,
  'next_key_id': '2027-02',
  'placeholder_key_ids': ['2027-02'],
  'keys': {
    signingKeyId: base64.encode(publicKey),
    '2027-02': base64.encode(Uint8List(32)..[0] = 9),
  },
});
