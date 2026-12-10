import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Use the TTFs in `google_fonts/` instead of fetching families at runtime.
///
/// First-run and offline devices cannot reach `fonts.gstatic.com`. The
/// bundled files must keep the google_fonts API names (`Inter-Regular.ttf`,
/// `BricolageGrotesque-ExtraBold.ttf`, `Imbue-Bold.ttf`).
///
/// Embedded in the host (Smart Gen pane), the global
/// `GoogleFonts.config.allowRuntimeFetching = false` flip is deliberately NOT
/// set here: it would break the host's own runtime font fetching for every
/// family it loads on demand. The bundled TTFs still resolve through the
/// asset manifest's suffix matching, so memex's families work either way.
void configureBundledGoogleFonts() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      ['google_fonts', 'Inter'],
      await rootBundle.loadString('packages/memex/google_fonts/OFL-Inter.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      ['google_fonts', 'Bricolage Grotesque'],
      await rootBundle.loadString('packages/memex/google_fonts/OFL-BricolageGrotesque.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      ['google_fonts', 'Imbue'],
      await rootBundle.loadString('packages/memex/google_fonts/OFL-Imbue.txt'),
    );
  });
}
