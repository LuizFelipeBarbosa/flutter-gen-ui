import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;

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
    final ic = exIc(PhosphorIconsRegular.note, 18, _C.ink);
    final b = Container(
      width: 34,
      height: 34,
      decoration: bayHopSquircleDecoration(
        color: _C.surfaceSubtle,
        radius: 10,
        borderColor: _C.hairline,
      ),
      child: ic,
    );
    final h = exE(Text('Summary', style: _T.display(size: 16.5)));
    final s = TextButton.styleFrom(
      foregroundColor: _C.teal,
      visualDensity: .compact,
    );
    const rk = ValueKey('genui-plain-answer-retry');
    const rl = Text('Refresh full view');
    final btn = TextButton.icon(
      key: rk,
      onPressed: onShowAsCards,
      style: s,
      icon: exIc(PhosphorIconsRegular.arrowClockwise, 15, _C.teal),
      label: rl,
    );
    final hdr = exRowC([b, h], 11);
    final col = exCol([hdr, Text(text, style: _T.ink2), btn], 10);
    const k = ValueKey('genui-plain-answer-card');
    return bayHopCard(key: k, child: col);
  }
}
