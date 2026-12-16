import 'package:web/web.dart' as web;

import 'opening_address.dart';

Uri takeOpeningAddress() {
  final address = Uri.base;
  if (signInLinkFields(address).isNotEmpty) {
    final location = web.window.location;
    web.window.history.replaceState(
      null,
      '',
      '${location.pathname}${location.search}',
    );
  }
  return address;
}
