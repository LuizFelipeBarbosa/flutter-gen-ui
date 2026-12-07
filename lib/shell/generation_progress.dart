import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

String generationPhaseFor(String raw, {bool explore = false}) {
  if (raw.trim().isEmpty || !raw.contains('createSurface')) {
    return explore ? 'Finding places nearby…' : 'Checking routes & schedules…';
  }
  final n = '"component"'.allMatches(raw).length;
  if (explore) {
    return n == 0 ? 'Putting together your guide…' : 'Loading details…';
  }
  return n == 0 ? 'Comparing options…' : 'Preparing route details…';
}

class GenerationProgress extends StatelessWidget {
  const GenerationProgress({
    required this.liveResponse,
    required this.child,
    this.explore = false,
    super.key,
  });
  final ValueListenable<String> liveResponse;
  final Widget child;
  final bool explore;
  @override
  Widget build(BuildContext context) {
    final st = BayHopText.muted.copyWith(fontWeight: .w600);
    return ValueListenableBuilder<String>(
      valueListenable: liveResponse,
      child: child,
      builder: (_, v, c) => exColS([
        Text(generationPhaseFor(v, explore: explore), style: st),
        c!,
      ], 8),
    );
  }
}
