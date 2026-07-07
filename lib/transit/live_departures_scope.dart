import 'package:bayhop/transit/live_departures_client.dart';
import 'package:flutter/widgets.dart';

/// Exposes the app's shared [LiveDeparturesClient] to generated departures
/// boards.
///
/// The shell owns one client for the whole app so the 511/Transitland
/// discovery lists and the per-stop departure cache survive board unmounts
/// and are shared across every board a model response renders. Boards must
/// tolerate a missing scope (widget tests pump them standalone): [maybeOf]
/// returns null and the board falls back to a client it owns itself.
class LiveDeparturesScope extends InheritedWidget {
  const LiveDeparturesScope({
    required this.client,
    required super.child,
    super.key,
  });

  /// The shared client; never closed by consumers.
  final LiveDeparturesClient client;

  static LiveDeparturesClient? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiveDeparturesScope>()?.client;

  @override
  bool updateShouldNotify(LiveDeparturesScope oldWidget) =>
      client != oldWidget.client;
}
