import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

String generationPhaseFor(String raw) {
  if (raw.trim().isEmpty || !raw.contains('createSurface')) return 'Thinking…';
  final n = '"component"'.allMatches(raw).length;
  return n == 0 ? 'Designing your cards…' : 'Building card $n…';
}

class GenerationProgress extends StatelessWidget {
  const GenerationProgress({
    required this.liveResponse,
    required this.child,
    super.key,
  });
  final ValueListenable<String> liveResponse;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final st = BayHopText.muted.copyWith(fontWeight: .w600);
    return ValueListenableBuilder<String>(
      valueListenable: liveResponse,
      child: child,
      builder: (_, v, c) =>
          exColS([Text(generationPhaseFor(v), style: st), c!], 8),
    );
  }
}
