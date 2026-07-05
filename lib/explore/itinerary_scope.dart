import 'package:bayhop/explore/itinerary.dart';
import 'package:flutter/widgets.dart';

/// Exposes the app's [ItineraryController] to generated card widgets.
///
/// Catalog cards use this to render an "already saved" state on their add
/// buttons. It is an [InheritedNotifier], so dependents rebuild when the
/// itinerary changes. Cards must tolerate a missing scope (widget tests pump
/// them standalone): [maybeOf] returns null and cards fall back to the plain
/// add button.
class ItineraryScope extends InheritedNotifier<ItineraryController> {
  const ItineraryScope({
    required ItineraryController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static ItineraryController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ItineraryScope>()?.notifier;
}
