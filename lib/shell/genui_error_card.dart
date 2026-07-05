import 'package:bayhop/conversation.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';

/// Shown when a generation turn fails after its retry.
///
/// Failures used to silently revert the result area to idle content, which is
/// exactly the "GenUI sometimes does nothing" bug. This card names what went
/// wrong, shows the model's prose answer when it produced text instead of
/// cards, and offers a retry.
class GenUiErrorCard extends StatelessWidget {
  const GenUiErrorCard({
    required this.error,
    required this.onRetry,
    this.latestText = '',
    super.key,
  });

  /// The terminal error of the last turn.
  final GenUiTurnError error;

  /// Re-runs the failed request.
  final VoidCallback onRetry;

  /// Prose the model produced instead of cards, if any.
  final String latestText;

  @override
  Widget build(BuildContext context) {
    final prose = latestText.trim();
    final hasProse = prose.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: bayHopCardDecoration(radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0x24E8920B),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  hasProse ? Icons.short_text_rounded : Icons.cloud_off_rounded,
                  size: 19,
                  color: BayHopColors.warn,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  _title(hasProse: hasProse),
                  style: BayHopText.display(size: 16),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            hasProse ? prose : _body(),
            maxLines: hasProse ? null : 4,
            overflow: hasProse ? null : TextOverflow.ellipsis,
            style: BayHopText.body(
              size: 13.5,
              color: BayHopColors.ink2,
              height: 1.4,
            ),
          ),
          if (hasProse) ...[
            const SizedBox(height: 8),
            Text(
              'Cards didn’t render for this answer — try again for '
              'the full view.',
              style: BayHopText.body(size: 12, color: BayHopColors.muted),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const ValueKey('genui-error-retry'),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  String _title({required bool hasProse}) {
    if (hasProse) return 'Here’s the short answer';
    return switch (error.kind) {
      GenUiTurnErrorKind.timeout => 'That took too long',
      GenUiTurnErrorKind.api => 'Couldn’t reach the service',
      GenUiTurnErrorKind.invalidResponse => 'Couldn’t build that view',
    };
  }

  String _body() {
    return switch (error.kind) {
      GenUiTurnErrorKind.timeout =>
        'The model didn’t answer in time. Check your connection and try '
            'again.',
      GenUiTurnErrorKind.api => error.message,
      GenUiTurnErrorKind.invalidResponse =>
        '${error.message} Trying again usually fixes it.',
    };
  }
}
