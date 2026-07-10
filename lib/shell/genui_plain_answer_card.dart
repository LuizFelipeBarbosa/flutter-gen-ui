import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';

/// Shows a clean prose-only model answer when no A2UI surface was returned.
class GenUiPlainAnswerCard extends StatelessWidget {
  const GenUiPlainAnswerCard({
    required this.text,
    required this.onShowAsCards,
    super.key,
  });

  final String text;
  final VoidCallback onShowAsCards;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('genui-plain-answer-card'),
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
                  gradient: BayHopColors.aiGradient,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 18,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  'Here’s the answer',
                  style: BayHopText.display(size: 16),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            text,
            style: BayHopText.body(
              size: 13.5,
              color: BayHopColors.ink2,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            key: const ValueKey('genui-plain-answer-retry'),
            onPressed: onShowAsCards,
            style: TextButton.styleFrom(
              foregroundColor: BayHopColors.aiBlue,
              visualDensity: VisualDensity.compact,
            ),
            child: const Text('Show as cards'),
          ),
        ],
      ),
    );
  }
}
