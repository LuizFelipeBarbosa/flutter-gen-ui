import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

String generationPhaseFor(
  String raw, {
  bool explore = false,
  String? statusMessage,
}) {
  if (statusMessage != null && statusMessage.trim().isNotEmpty) {
    return statusMessage.trim();
  }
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
    this.statusMessage,
    super.key,
  });
  final ValueListenable<String> liveResponse;
  final String? statusMessage;
  final Widget child;
  final bool explore;
  @override
  Widget build(BuildContext context) {
    final st = BayHopText.muted.copyWith(fontWeight: .w600);
    return ValueListenableBuilder<String>(
      valueListenable: liveResponse,
      child: child,
      builder: (_, v, c) => exColS([
        Text(
          generationPhaseFor(
            v,
            explore: explore,
            statusMessage: statusMessage,
          ),
          style: st,
        ),
        c!,
      ], 8),
    );
  }
}

class StreamingSurfaceBanner extends StatelessWidget {
  const StreamingSurfaceBanner({
    required this.liveResponse,
    this.statusMessage,
    super.key,
  });
  final ValueListenable<String> liveResponse;
  final String? statusMessage;

  @override
  Widget build(BuildContext context) {
    final st = BayHopText.muted.copyWith(fontWeight: .w600);
    return ValueListenableBuilder<String>(
      valueListenable: liveResponse,
      builder: (_, v, _) {
        final label = statusMessage?.trim().isNotEmpty == true
            ? statusMessage!.trim()
            : 'Refining view… (${'"component"'.allMatches(v).length} blocks)';
        return exBox(
          exRowC([
            const BayHopLiveDot(size: 7, color: BayHopColors.accent),
            exE(Text(label, style: st, maxLines: 1, overflow: .ellipsis)),
          ], 8),
          BayHopColors.chipBg,
          12,
          p: exHv(12, 8),
        );
      },
    );
  }
}
