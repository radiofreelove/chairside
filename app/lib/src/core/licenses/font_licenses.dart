import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;

bool _bundledFontLicensesRegistered = false;

/// Registers the bundled SIL Open Font License notices for Chairside's offline
/// typography (`Source Serif 4`, `Atkinson Hyperlegible Next`, and
/// `Atkinson Hyperlegible Mono`) once per process.
void registerBundledFontLicenses() {
  if (_bundledFontLicensesRegistered) return;
  _bundledFontLicensesRegistered = true;
  LicenseRegistry.addLicense(() async* {
    String oflText;
    try {
      oflText = await rootBundle.loadString('assets/fonts/OFL.txt');
    } catch (_) {
      oflText =
          'Source Serif 4, Atkinson Hyperlegible Next, and Atkinson Hyperlegible Mono '
          'are licensed under the SIL Open Font License, Version 1.1.';
    }
    yield LicenseEntryWithLineBreaks(
      const <String>[
        'Source Serif 4',
        'Atkinson Hyperlegible Next',
        'Atkinson Hyperlegible Mono',
      ],
      oflText,
    );
  });
}
