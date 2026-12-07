import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
const _r11 = BorderRadius.all(.circular(11));
const _dec = BoxDecoration(gradient: _C.aiGradient, borderRadius: _r11);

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
    final ic = exIc(Icons.chat_bubble_outline_rounded, 18, Colors.white);
    final b = Container(width: 34, height: 34, decoration: _dec, child: ic);
    final h = exE(Text('Here’s the answer', style: _T.display(size: 16)));
    final s = TextButton.styleFrom(
      foregroundColor: _C.aiBlue,
      visualDensity: .compact,
    );
    const rk = ValueKey('genui-plain-answer-retry');
    const rl = Text('Show as cards');
    final btn = TextButton(
      key: rk,
      onPressed: onShowAsCards,
      style: s,
      child: rl,
    );
    final hdr = exRowC([b, h], 11);
    final col = exCol([hdr, Text(text, style: _T.ink2), btn], 10);
    const k = ValueKey('genui-plain-answer-card');
    return bayHopCard(key: k, radius: 18, child: col);
  }
}
