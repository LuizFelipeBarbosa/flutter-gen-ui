// Font registration hangs in the browser test harness; the VM run is what
// proves the asset-manifest naming contract (real-web behavior is covered
// by the release-build verification flows).
@TestOn('vm')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Locks the bundled-asset naming contract: google_fonts resolves a style
  // to `<fontFamily>-<Variant>.ttf` in the asset manifest (fontFamily has no
  // spaces, e.g. HankenGrotesk-Regular.ttf) before falling back to a
  // network fetch. With fetching disabled, a mismatch between the files in
  // assets/google_fonts/ and the styles main() warms throws here instead of
  // silently re-introducing a startup network dependency.
  test('the styles main() warms resolve from bundled assets', () async {
    GoogleFonts.config.allowRuntimeFetching = false;
    addTearDown(() => GoogleFonts.config.allowRuntimeFetching = true);

    GoogleFonts.hankenGrotesk();
    GoogleFonts.hankenGrotesk(fontWeight: FontWeight.w500);
    GoogleFonts.bricolageGrotesque(fontWeight: FontWeight.w600);
    GoogleFonts.bricolageGrotesque(fontWeight: FontWeight.w700);
    GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w600);

    await GoogleFonts.pendingFonts();
  });

  test('every weight the app renders resolves from bundled assets', () async {
    GoogleFonts.config.allowRuntimeFetching = false;
    addTearDown(() => GoogleFonts.config.allowRuntimeFetching = true);

    // BayHopText.body/display/mono weights in use across lib/ (see
    // assets/google_fonts/).
    for (final weight in const [
      FontWeight.w400,
      FontWeight.w500,
      FontWeight.w600,
      FontWeight.w700,
      FontWeight.w800,
      FontWeight.w900,
    ]) {
      GoogleFonts.hankenGrotesk(fontWeight: weight);
    }
    for (final weight in const [FontWeight.w600, FontWeight.w700]) {
      GoogleFonts.bricolageGrotesque(fontWeight: weight);
    }
    for (final weight in const [
      FontWeight.w500,
      FontWeight.w600,
      FontWeight.w700,
      FontWeight.w800,
    ]) {
      GoogleFonts.jetBrainsMono(fontWeight: weight);
    }

    await GoogleFonts.pendingFonts();
  });
}
