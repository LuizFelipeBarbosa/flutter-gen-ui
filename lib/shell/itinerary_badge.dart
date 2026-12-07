import 'dart:async';

import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _sc = Color(0x29121C26);
const _sh = [BoxShadow(color: _sc, blurRadius: 20, offset: .new(0, 6))];
TweenSequenceItem<double> _s(double a, double b, Curve c, double w) => .new(
  tween: Tween(begin: a, end: b).chain(CurveTween(curve: c)),
  weight: w,
);

class ItineraryBadge extends StatefulWidget {
  const ItineraryBadge({
    required this.controller,
    required this.onTap,
    super.key,
  });
  final ItineraryController controller;
  final VoidCallback onTap;
  @override
  State<ItineraryBadge> createState() => _State();
}

class _State extends State<ItineraryBadge> with SingleTickerProviderStateMixin {
  static const _d = Duration(milliseconds: 200);
  static const _hd = Duration(milliseconds: 380);
  static const Curve _e = Curves.easeOutCubic;
  static final _sl = Tween<Offset>(begin: const .new(0, 0.6), end: .zero);
  ItineraryController get _c => widget.controller;
  late final _hop = AnimationController(vsync: this, duration: _hd);
  late final Animation<double> _scale = TweenSequence([
    _s(1, 1.22, _e, 40),
    _s(1.22, 1, Curves.easeOutBack, 60),
  ]).animate(_hop);
  late int _last = _c.value.length;
  @override
  void initState() {
    super.initState();
    _c.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant ItineraryBadge old) {
    super.didUpdateWidget(old);
    if (old.controller == _c) return;
    old.controller.removeListener(_onChanged);
    _c.addListener(_onChanged);
    _last = _c.value.length;
  }

  @override
  void dispose() {
    _c.removeListener(_onChanged);
    _hop.dispose();
    super.dispose();
  }

  void _onChanged() {
    final n = _c.value.length;
    if (n > _last) unawaited(_hop.forward(from: 0));
    if (n > _last && !kIsWeb) unawaited(HapticFeedback.lightImpact());
    setState(() => _last = n);
  }

  Widget _t(Widget c, Animation<double> a) => FadeTransition(
    opacity: a,
    child: SlideTransition(position: _sl.animate(a), child: c),
  );
  @override
  Widget build(BuildContext context) {
    final n = _c.value.length;
    final vis = n > 0;
    final st = BayHopText.mono(size: 14, weight: .w800);
    final v = Text('$n', key: ValueKey(n), style: st);
    final sw = AnimatedSwitcher(duration: _d, transitionBuilder: _t, child: v);
    final ic = exIc(Icons.bookmark_rounded, 18, BayHopColors.aiPurple);
    final row = Row(mainAxisSize: .min, spacing: 6, children: [ic, sw]);
    Widget c = BayHopFrostedSurface(
      key: const ValueKey('itinerary-badge'),
      borderRadius: const .all(.circular(999)),
      blur: 18,
      opacity: 0.82,
      boxShadow: _sh,
      child: exTap(exPadE(exHv(13, 10), row), widget.onTap, 999),
    );
    c = Tooltip(message: 'Itinerary', child: c);
    c = ScaleTransition(scale: _scale, child: c);
    c = AnimatedScale(scale: vis ? 1 : 0.7, duration: _d, curve: _e, child: c);
    c = AnimatedOpacity(opacity: vis ? 1 : 0, duration: _d, child: c);
    return IgnorePointer(ignoring: !vis, child: c);
  }
}
