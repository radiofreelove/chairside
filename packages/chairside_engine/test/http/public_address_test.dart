import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

void main() {
  group('addresses that anyone on the internet can reach', () {
    for (final address in [
      '1.1.1.1',
      '8.8.8.8',
      '100.63.255.255',
      '100.128.0.0',
      '172.15.255.255',
      '172.32.0.0',
      '192.167.255.255',
      '192.169.0.0',
      '198.17.255.255',
      '198.20.0.0',
      '223.255.255.255',
      '2606:4700::1111',
      '2a00:1450:4001:81b::200e',
      '2001:4860:4860::8888',
    ]) {
      test(address, () {
        expect(isPublicAddress(InternetAddress(address)), isTrue);
      });
    }
  });

  group('addresses that must never be contacted', () {
    for (final (address, reason) in [
      ('0.0.0.0', 'this network'),
      ('0.1.2.3', 'this network'),
      ('10.0.0.1', 'private'),
      ('10.255.255.255', 'private'),
      ('100.64.0.1', 'carrier network'),
      ('100.127.255.255', 'carrier network'),
      ('127.0.0.1', 'loopback'),
      ('127.255.255.254', 'loopback'),
      ('169.254.169.254', 'cloud metadata'),
      ('172.16.0.1', 'private'),
      ('172.31.255.255', 'private'),
      ('192.0.0.8', 'protocol assignments'),
      ('192.0.2.1', 'documentation'),
      ('192.88.99.1', 'old 6to4 relay'),
      ('192.168.1.1', 'private'),
      ('198.18.0.1', 'benchmarking'),
      ('198.19.255.255', 'benchmarking'),
      ('198.51.100.7', 'documentation'),
      ('203.0.113.9', 'documentation'),
      ('224.0.0.1', 'multicast'),
      ('239.255.255.255', 'multicast'),
      ('240.0.0.1', 'reserved'),
      ('255.255.255.255', 'broadcast'),
      ('::', 'unspecified'),
      ('::1', 'loopback'),
      ('::ffff:127.0.0.1', 'IPv4 inside IPv6'),
      ('::ffff:8.8.8.8', 'IPv4 inside IPv6'),
      ('64:ff9b::a00:1', 'IPv4 inside IPv6'),
      ('100::1', 'discard only'),
      ('2001::1', 'Teredo'),
      ('2001:2::1', 'benchmarking'),
      ('2001:db8::1', 'documentation'),
      ('2002:7f00:1::', '6to4 around loopback'),
      ('3fff::1', 'documentation'),
      ('fc00::1', 'private'),
      ('fdff::1', 'private'),
      ('fe80::1', 'link local'),
      ('fec0::1', 'old site local'),
      ('ff02::1', 'multicast'),
    ]) {
      test('$address, $reason', () {
        expect(isPublicAddress(InternetAddress(address)), isFalse);
      });
    }

    test('a local socket file', () {
      final socket = InternetAddress(
        '/tmp/x.sock',
        type: InternetAddressType.unix,
      );
      expect(isPublicAddress(socket), isFalse);
    });
  });
}
