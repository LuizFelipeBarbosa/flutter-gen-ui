import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

String generationPhaseFor(String raw, {String? statusMessage}) {
  if (statusMessage != null && statusMessage.trim().isNotEmpty) {
    return statusMessage.trim();
  }
  if (raw.trim().isEmpty || !raw.contains('createSurface')) return 'Thinking…';
  final n = '"component"'.allMatches(raw).length;
  return n == 0 ? 'Designing your cards…' : 'Building card $n…';
}

class GenerationProgress extends StatelessWidget {
  const GenerationProgress({
    required this.liveResponse,
    required this.child,
    this.statusMessage,
    super.key,
  });
  final ValueListenable<String> liveResponse;
  final String? statusMessage;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final st = BayHopText.muted.copyWith(fontWeight: .w600);
    return ValueListenableBuilder<String>(
      valueListenable: liveResponse,
      child: child,
      builder: (_, v, c) => exColS([
        Text(generationPhaseFor(v, statusMessage: statusMessage), style: st),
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
            const BayHopLiveDot(size: 7, color: BayHopColors.aiPurple),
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
