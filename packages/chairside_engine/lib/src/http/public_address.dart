import 'dart:io';
import 'dart:typed_data';

/// Whether [address] belongs to the public internet.
///
/// Private networks, this machine, cloud metadata services, documentation
/// ranges, and every form that hides an IPv4 address inside an IPv6 address
/// are refused. The ranges come from the IANA special-purpose registries.
bool isPublicAddress(InternetAddress address) => switch (address.type) {
  InternetAddressType.IPv4 => !_blocked4.any(
    (range) => range.contains(address.rawAddress),
  ),
  InternetAddressType.IPv6 =>
    _global6.contains(address.rawAddress) &&
        !_blocked6.any((range) => range.contains(address.rawAddress)),
  _ => false,
};

/// Every address that starts with the same [bits] as [start].
final class _Range {
  _Range(String start, this.bits) : _start = InternetAddress(start).rawAddress;

  final Uint8List _start;
  final int bits;

  bool contains(Uint8List address) {
    for (var bit = 0; bit < bits; bit++) {
      final mask = 0x80 >> (bit % 8);
      if ((address[bit ~/ 8] ^ _start[bit ~/ 8]) & mask != 0) return false;
    }
    return true;
  }
}

final _blocked4 = [
  _Range('0.0.0.0', 8),
  _Range('10.0.0.0', 8),
  _Range('100.64.0.0', 10),
  _Range('127.0.0.0', 8),
  _Range('169.254.0.0', 16),
  _Range('172.16.0.0', 12),
  _Range('192.0.0.0', 24),
  _Range('192.0.2.0', 24),
  _Range('192.88.99.0', 24),
  _Range('192.168.0.0', 16),
  _Range('198.18.0.0', 15),
  _Range('198.51.100.0', 24),
  _Range('203.0.113.0', 24),
  _Range('224.0.0.0', 4),
  _Range('240.0.0.0', 4),
];

/// The only part of IPv6 that is handed out for public use.
final _global6 = _Range('2000::', 3);

final _blocked6 = [
  _Range('2001::', 23),
  _Range('2001:db8::', 32),
  _Range('2002::', 16),
  _Range('3fff::', 20),
];
