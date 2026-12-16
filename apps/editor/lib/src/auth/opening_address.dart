/// The address the Editor was opened at, read once at start-up.
///
/// A desk sign-in link from Supabase Auth returns to the Editor with the
/// session, or the reason it failed, in the address fragment
/// (`#access_token=...` or `#error=...`). The Editor reads that address
/// before it starts, then takes the fragment out of the address bar and the
/// tab's history, so the tokens are not left on screen or in a bookmark.
library;

import 'opening_address_none.dart'
    if (dart.library.js_interop) 'opening_address_web.dart'
    as platform;

/// The address the Editor was opened at. On the web this also removes a
/// sign-in link's fragment from the address bar; elsewhere (tests) it has
/// no fragment.
Uri takeOpeningAddress() => platform.takeOpeningAddress();

/// The fields a sign-in link left in [address]'s fragment, or an empty map
/// when it left none.
Map<String, String> signInLinkFields(Uri address) {
  if (address.fragment.isEmpty) return const {};
  try {
    final fields = Uri.splitQueryString(address.fragment);
    final fromLink =
        fields.containsKey('access_token') ||
        fields.containsKey('error') ||
        fields.containsKey('error_code') ||
        fields.containsKey('error_description');
    return fromLink ? fields : const {};
  } on FormatException {
    return const {};
  }
}
