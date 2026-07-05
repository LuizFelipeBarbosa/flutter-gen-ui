import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';

/// A small frosted circle that recenters the map on the user's location.
///
/// While follow mode is on ([isActive]) it fills solid blue; tapping it then
/// turns follow mode back off.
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
    return BayHopFrostedSurface(
      borderRadius: const BorderRadius.all(Radius.circular(999)),
      blur: 18,
      opacity: 0.82,
      boxShadow: const [
        BoxShadow(
          color: Color(0x29121C26),
          blurRadius: 20,
          offset: Offset(0, 6),
        ),
      ],
      child: Material(
        color: isActive ? BayHopColors.aiBlue : Colors.transparent,
        child: InkWell(
          key: const ValueKey('map-recenter-button'),
          borderRadius: BorderRadius.circular(999),
          onTap: onPressed,
          child: Tooltip(
            message: isActive
                ? 'Following your location'
                : 'Recenter on my location',
            child: SizedBox.square(
              dimension: 44,
              child: Icon(
                Icons.near_me_rounded,
                size: 20,
                color: isActive ? Colors.white : BayHopColors.aiBlue,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
