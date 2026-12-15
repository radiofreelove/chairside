/// Which network addresses the pipeline may connect to.
library;

import 'dart:io';
import 'dart:typed_data';

/// Whether [address] is a public internet address the pipeline may reach.
///
/// Everything that is not global unicast is refused: loopback, private and
/// shared ranges, link-local, multicast, documentation and benchmarking
/// ranges, and IPv6 forms that can carry an IPv4 address (mapped, NAT64,
/// 6to4, Teredo). Refusing those transition forms outright is simpler and
/// safer than unpacking them.
bool isPublicAddress(InternetAddress address) => switch (address.type) {
  InternetAddressType.IPv4 => _isPublicV4(address.rawAddress),
  InternetAddressType.IPv6 => _isPublicV6(address.rawAddress),
  _ => false,
};

bool _isPublicV4(Uint8List b) {
  if (b.length != 4) return false;
  final a0 = b[0];
  final a1 = b[1];
  final a2 = b[2];
  return !(a0 == 0 || // this network
      a0 == 10 || // private
      (a0 == 100 && a1 >= 64 && a1 <= 127) || // shared address space
      a0 == 127 || // loopback
      (a0 == 169 && a1 == 254) || // link-local
      (a0 == 172 && a1 >= 16 && a1 <= 31) || // private
      (a0 == 192 && a1 == 0 && a2 == 0) || // IETF protocol assignments
      (a0 == 192 && a1 == 0 && a2 == 2) || // documentation
      (a0 == 192 && a1 == 88 && a2 == 99) || // 6to4 relay anycast
      (a0 == 192 && a1 == 168) || // private
      (a0 == 198 && (a1 == 18 || a1 == 19)) || // benchmarking
      (a0 == 198 && a1 == 51 && a2 == 100) || // documentation
      (a0 == 203 && a1 == 0 && a2 == 113) || // documentation
      a0 >= 224); // multicast, reserved and broadcast
}

bool _isPublicV6(Uint8List b) {
  if (b.length != 16) return false;
  // Only global unicast (2000::/3) is allowed.
  if ((b[0] & 0xe0) != 0x20) return false;
  final first = (b[0] << 8) | b[1];
  final second = (b[2] << 8) | b[3];
  if (first == 0x2001 && second < 0x0200) return false; // 2001::/23
  if (first == 0x2001 && second == 0x0db8) return false; // documentation
  if (first == 0x2002) return false; // 6to4
  if (first == 0x3fff && second < 0x1000) return false; // documentation
  return true;
}
