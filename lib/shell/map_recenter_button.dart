import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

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
    final fg = isActive ? Colors.white : BayHopColors.ink;
    final bg = isActive ? BayHopColors.teal : BayHopColors.surface;
    final bd = isActive ? BayHopColors.teal : BayHopColors.border;
    final m = isActive ? 'Following your location' : 'Recenter on my location';
    final ic = Icon(
      isActive
          ? PhosphorIconsFill.navigationArrow
          : PhosphorIconsRegular.navigationArrow,
      size: 21,
      color: fg,
    );
    final sq = SizedBox.square(dimension: 54, child: ic);
    const k = ValueKey('map-recenter-button');
    final tap = InkWell(
      key: k,
      borderRadius: .circular(14),
      onTap: onPressed,
      child: sq,
    );
    return Tooltip(
      message: m,
      child: BayHopSurface(
        radius: 14,
        color: bg,
        borderColor: bd,
        child: Material(type: .transparency, child: tap),
      ),
    );
  }
}
