import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
const _inv = 'Try again in a moment.';
const _timeout =
    'This request took too long. Check your connection and try again.';
const _noCards = 'Full trip details did not load — try again to refresh.';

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
    final hasProse = prose.isNotEmpty && !_looksLikeCodeOrJson(prose);
    final isCfg = error.kind == .config;
    final m = error.message;
    final (t, b) = switch (error.kind) {
      .config => ('Configuration required', m),
      .api => ('Couldn’t reach the service', m),
      .timeout => ('Request timed out', _timeout),
      .invalidResponse => ('Couldn’t load that view', '$m $_inv'),
    };
    final showProse = hasProse && !isCfg && error.kind != .timeout;
    final i = isCfg
        ? PhosphorIconsRegular.key
        : hasProse
        ? PhosphorIconsRegular.article
        : PhosphorIconsRegular.cloudSlash;
    final sq = SizedBox.square(
      dimension: 34,
      child: exIc(i, 18, _C.warnText),
    );
    final badge = Container(
      decoration: bayHopSquircleDecoration(
        color: _C.warnSurface,
        radius: 10,
        borderColor: const Color(0xFFE7D3AA),
      ),
      child: sq,
    );
    final title = showProse ? 'Quick summary' : t;
    final ht = exE(Text(title, style: _T.display(size: 16.5)));
    final hdr = exRowC([badge, ht], 11);
    final full = hasProse || isCfg;
    final ml = full ? null : 4;
    final ov = full ? null : TextOverflow.ellipsis;
    final txt = showProse ? prose : b;
    final body = Text(txt, maxLines: ml, overflow: ov, style: _T.ink2);
    const k = ValueKey('genui-error-retry');
    const l = Text('Try again');
    final ri = exIc(PhosphorIconsRegular.arrowClockwise, 16);
    final r = FilledButton.icon(key: k, onPressed: onRetry, icon: ri, label: l);
    final note = showProse ? Text(_noCards, style: _T.muted) : null;
    final ch = [hdr, body, ?note, if (!isCfg) r];
    return bayHopCard(child: exCol(ch, 10));
  }

  static bool _looksLikeCodeOrJson(String s) =>
      s.startsWith('```') ||
      s.startsWith('{') ||
      s.startsWith('[') ||
      s.contains('"createSurface"') ||
      s.contains('"updateComponents"');
}

class GenUiDegradedBanner extends StatelessWidget {
  const GenUiDegradedBanner({required this.onRegenerate, super.key});
  final VoidCallback onRegenerate;
  @override
  Widget build(BuildContext context) {
    final ic = exIc(PhosphorIconsRegular.info, 18, _C.warnText);
    final st = exSt(13, _C.warnText, .w600);
    final lb = exE(Text('Some details couldn’t be loaded', style: st));
    final s = TextButton.styleFrom(
      foregroundColor: _C.warnText,
      visualDensity: .compact,
    );
    const k = ValueKey('genui-degraded-regenerate');
    const l = Text('Refresh');
    final b = TextButton(key: k, onPressed: onRegenerate, style: s, child: l);
    const dk = ValueKey('genui-degraded-banner');
    final r = exRowC([ic, lb, b], 10);
    return Container(
      key: dk,
      width: .infinity,
      padding: exHv(13, 9),
      decoration: bayHopSquircleDecoration(
        color: _C.warnSurface,
        radius: 12,
        borderColor: const Color(0xFFE7D3AA),
      ),
      child: r,
    );
  }
}
