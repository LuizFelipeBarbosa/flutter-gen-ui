import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Derives a short generation phase from a model's raw streaming response.
String generationPhaseFor(String raw) {
  if (raw.trim().isEmpty || !raw.contains('createSurface')) {
    return 'Thinking…';
  }

  const componentToken = '"component"';
  if (!raw.contains(componentToken)) return 'Designing your cards…';

  var componentCount = 0;
  var searchStart = 0;
  while (true) {
    final match = raw.indexOf(componentToken, searchStart);
    if (match == -1) break;
    componentCount++;
    searchStart = match + componentToken.length;
  }

  return 'Building card $componentCount…';
}

/// Adds a live generation phase above an existing loading skeleton.
class GenerationProgress extends StatelessWidget {
  const GenerationProgress({
    required this.liveResponse,
    required this.child,
    super.key,
  });

  /// The model's live raw response, inspected only for progress markers.
  final ValueListenable<String> liveResponse;

  /// The existing loading skeleton displayed below the phase label.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: liveResponse,
      child: child,
      builder: (context, value, child) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              generationPhaseFor(value),
              style: BayHopText.body(
                size: 12.5,
                weight: FontWeight.w600,
                color: BayHopColors.muted,
              ),
            ),
            const SizedBox(height: 8),
            child!,
          ],
        );
      },
    );
  }
}
