import 'package:bayhop/explore/game_progress.dart';
import 'package:flutter/widgets.dart';

/// Exposes the app's [GameProgressController] to generated game cards.
///
/// Cards use this to render live checkpoint check-off state and earned
/// badges. It is an [InheritedNotifier], so dependents rebuild when progress
/// changes. Cards must tolerate a missing scope (widget tests pump them
/// standalone): [maybeOf] returns null and cards render unchecked state.
class GameProgressScope extends InheritedNotifier<GameProgressController> {
  const GameProgressScope({
    required GameProgressController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static GameProgressController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GameProgressScope>()?.notifier;
}
