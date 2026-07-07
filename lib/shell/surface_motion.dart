import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Tracks whether the shell chrome is in motion — a sheet drag/snap or a
/// map camera move — so frosted surfaces can drop their backdrop blur for
/// the duration of the gesture. Re-blurring a `BackdropFilter` every frame
/// while its backdrop slides underneath is the shell's dominant paint cost.
class SurfaceMotionController extends ValueNotifier<bool> {
  SurfaceMotionController({
    this.settleDelay = const Duration(milliseconds: 160),
  }) : super(false);

  /// How long after the last sheet-size event the chrome counts as settled.
  final Duration settleDelay;

  Timer? _settleTimer;
  bool _sheetMoving = false;
  bool _cameraMoving = false;

  /// Marks transient sheet motion; each call re-arms the settle timer that
  /// clears the flag once size events stop arriving.
  void bumpSheetMotion() {
    _settleTimer?.cancel();
    _settleTimer = Timer(settleDelay, () {
      _sheetMoving = false;
      _recompute();
    });
    _sheetMoving = true;
    _recompute();
  }

  /// Camera motion is level-triggered: the map reports explicit
  /// move-started and idle callbacks.
  void setCameraMoving({required bool moving}) {
    _cameraMoving = moving;
    _recompute();
  }

  void _recompute() {
    value = _sheetMoving || _cameraMoving;
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    super.dispose();
  }
}

/// Exposes the shell's [SurfaceMotionController] to `BayHopFrostedSurface`
/// instances anywhere under the shell Stack.
///
/// Surfaces must tolerate a missing scope (widget tests and modal routes
/// pump them standalone): [maybeOf] returns null and the surface keeps its
/// backdrop blur unconditionally.
class BayHopSurfaceMotionScope extends InheritedWidget {
  const BayHopSurfaceMotionScope({
    required this.motion,
    required super.child,
    super.key,
  });

  /// True while the shell chrome is in motion.
  final ValueListenable<bool> motion;

  static ValueListenable<bool>? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<BayHopSurfaceMotionScope>()
      ?.motion;

  @override
  bool updateShouldNotify(BayHopSurfaceMotionScope oldWidget) =>
      motion != oldWidget.motion;
}
