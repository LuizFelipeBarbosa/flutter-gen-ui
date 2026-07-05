import 'package:flutter/foundation.dart';

/// Whether the map camera should track the user's live fix.
///
/// Toggled by the recenter button; the map turns it back off when the user
/// pans away manually.
class MapFollowController extends ValueNotifier<bool> {
  MapFollowController() : super(false);

  void enable() => value = true;

  void disable() => value = false;

  void toggle() => value = !value;
}
