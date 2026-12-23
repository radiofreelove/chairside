/// Regular expressions shared, character for character, with the Swift app.
///
/// Code generation copies these strings into `ChairsideContract.swift`, so
/// both platforms accept exactly the same identifiers and links.
library;

/// A lowercase UUID.
const uuidPattern =
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';

/// A signing key id: the year and month the key was planned for.
const keyIdPattern = r'^[0-9]{4}-(?:0[1-9]|1[0-2])$';

/// A plain https link: a dotted host name, no user name, no unusual port, and
/// only characters that RFC 3986 allows.
const httpsUrlPattern =
    r'^https://[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?'
    r'(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+(?::443)?'
    r"(?:[/?#][A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=%]*)?$";

/// Standard base64 with padding and no line breaks.
const base64Pattern =
    r'^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$';

final _uuid = RegExp(uuidPattern);
final _keyId = RegExp(keyIdPattern);
final _httpsUrl = RegExp(httpsUrlPattern);

/// Whether [value] is a lowercase UUID.
bool isLowercaseUuid(String value) => _uuid.hasMatch(value);

/// Whether [value] is a signing key id such as `2027-01`.
bool isKeyId(String value) => _keyId.hasMatch(value);

/// Whether [value] is a plain https link that a reader can open safely.
bool isPlainHttpsUrl(String value) => _httpsUrl.hasMatch(value);
