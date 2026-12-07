import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';

const _p = BorderRadius.all(.circular(999));
const _sc = Color(0x29121C26);
const _sh = [BoxShadow(color: _sc, blurRadius: 20, offset: .new(0, 6))];

class MapRecenterButton extends StatelessWidget {
  const MapRecenterButton({
    required this.onPressed,
    this.isActive = false,
    super.key,
  });
  final VoidCallback onPressed;
  final bool isActive;
  @override
  Widget build(BuildContext context) {
    final fg = isActive ? Colors.white : BayHopColors.aiBlue;
    final bg = isActive ? BayHopColors.aiBlue : Colors.transparent;
    final m = isActive ? 'Following your location' : 'Recenter on my location';
    final ic = Icon(Icons.near_me_rounded, size: 20, color: fg);
    final sq = SizedBox.square(dimension: 44, child: ic);
    const k = ValueKey('map-recenter-button');
    final tap = InkWell(key: k, borderRadius: _p, onTap: onPressed, child: sq);
    return Tooltip(
      message: m,
      child: BayHopFrostedSurface(
        borderRadius: _p,
        blur: 18,
        opacity: 0.82,
        boxShadow: _sh,
        child: Material(color: bg, child: tap),
      ),
    );
  }
}
