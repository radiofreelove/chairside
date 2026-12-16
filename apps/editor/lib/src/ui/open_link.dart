/// Opens a link in a new browser tab.
library;

import 'open_link_none.dart'
    if (dart.library.js_interop) 'open_link_web.dart'
    as platform;

/// Opens [url] in a new tab, without giving the new page a handle on the
/// Editor. Does nothing outside a browser.
void openLink(String url) => platform.openLink(url);
