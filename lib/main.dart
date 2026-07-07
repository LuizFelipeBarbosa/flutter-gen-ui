import 'package:bayhop/app.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  for (final asset in const [
    'assets/google_fonts/OFL_HankenGrotesk.txt',
    'assets/google_fonts/OFL_SpaceGrotesk.txt',
    'assets/google_fonts/OFL_JetBrainsMono.txt',
  ]) {
    LicenseRegistry.addLicense(() async* {
      final license = await rootBundle.loadString(asset);
      yield LicenseEntryWithLineBreaks(<String>['google_fonts'], license);
    });
  }

  // Debug-only loudness: fail fast if a variant is missing from the bundled
  // assets instead of silently falling back to a network fetch. Release
  // keeps runtime fetching enabled as a graceful fallback for any missed
  // variant.
  assert(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    return true;
  }(), 'Disable runtime font fetching in debug builds only.');

  // Warm the variants the first frame actually renders (BayHopText
  // defaults: body w500 on Hanken, display w700 on Space Grotesk, mono w600
  // on JetBrains Mono) — a bare call would load Regular-400, which for the
  // display/mono families is a variant the app never uses.
  GoogleFonts.hankenGrotesk();
  GoogleFonts.hankenGrotesk(fontWeight: FontWeight.w500);
  GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w700);
  GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w600);
  await GoogleFonts.pendingFonts();

  runApp(const MainApp());
}
