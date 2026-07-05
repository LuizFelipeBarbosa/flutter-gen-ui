import 'package:bayhop/explore/explore_context.dart';
import 'package:flutter/widgets.dart';

/// Exposes the app's [ExploreContextController] to generated card widgets.
///
/// Cards like the hero and the context panel use this to overwrite
/// model-drafted weather/local-time strings with the live values. It is an
/// [InheritedNotifier], so dependents rebuild when the context changes.
/// Cards must tolerate a missing scope (widget tests pump them standalone):
/// [maybeOf] returns null and cards fall back to the model-provided strings.
class ExploreContextScope extends InheritedNotifier<ExploreContextController> {
  const ExploreContextScope({
    required ExploreContextController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static ExploreContextController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<ExploreContextScope>()
      ?.notifier;
}
