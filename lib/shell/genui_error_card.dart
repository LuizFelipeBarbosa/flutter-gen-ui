import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
const _inv = 'Trying again usually fixes it.';
const _timeout =
    'The model didn’t answer in time. Check your connection and try again.';
const _noCards =
    'Cards didn’t render for this answer — try again for the full view.';

class GenUiErrorCard extends StatelessWidget {
  const GenUiErrorCard({
    required this.error,
    required this.onRetry,
    this.latestText = '',
    super.key,
  });
  final GenUiTurnError error;
  final VoidCallback onRetry;
  final String latestText;
  @override
  Widget build(BuildContext context) {
    final prose = latestText.trim();
    final hasProse = prose.isNotEmpty;
    final isCfg = error.kind == .config;
    final m = error.message;
    final (t, b) = switch (error.kind) {
      .config => ('Missing API key', m),
      .api => ('Couldn’t reach the service', m),
      .timeout => ('That took too long', _timeout),
      .invalidResponse => ('Couldn’t build that view', '$m $_inv'),
    };
    final showProse = hasProse && !isCfg;
    final i = isCfg
        ? Icons.key_off_rounded
        : hasProse
        ? Icons.short_text_rounded
        : Icons.cloud_off_rounded;
    final sq = SizedBox.square(dimension: 34, child: exIc(i, 19, _C.warn));
    final badge = exBox(sq, const Color(0x24E8920B), 11);
    final title = showProse ? 'Here’s the short answer' : t;
    final ht = exE(Text(title, style: _T.display(size: 16)));
    final hdr = exRowC([badge, ht], 11);
    final full = hasProse || isCfg;
    final ml = full ? null : 4;
    final ov = full ? null : TextOverflow.ellipsis;
    final txt = showProse ? prose : b;
    final body = Text(txt, maxLines: ml, overflow: ov, style: _T.ink2);
    const k = ValueKey('genui-error-retry');
    const l = Text('Try again');
    final ri = exIc(Icons.refresh_rounded);
    final r = FilledButton.icon(key: k, onPressed: onRetry, icon: ri, label: l);
    final note = showProse ? Text(_noCards, style: _T.muted) : null;
    final ch = [hdr, body, ?note, if (!isCfg) r];
    return bayHopCard(radius: 18, child: exCol(ch, 10));
  }
}

class GenUiDegradedBanner extends StatelessWidget {
  const GenUiDegradedBanner({required this.onRegenerate, super.key});
  final VoidCallback onRegenerate;
  @override
  Widget build(BuildContext context) {
    final ic = exIc(Icons.info_outline_rounded, 19, _C.warn);
    final st = exSt(13, _C.warnText);
    final lb = exE(Text('Some details may not have rendered', style: st));
    final s = TextButton.styleFrom(
      foregroundColor: _C.warnText,
      visualDensity: .compact,
    );
    const k = ValueKey('genui-degraded-regenerate');
    const l = Text('Regenerate');
    final b = TextButton(key: k, onPressed: onRegenerate, style: s, child: l);
    const dk = ValueKey('genui-degraded-banner');
    final r = exRowC([ic, lb, b], 10);
    return bayHopCard(key: dk, radius: 16, padding: exHv(14, 10), child: r);
  }
}
