import 'dart:async';

import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The floating itinerary pill: a bookmark icon plus a live stop count.
///
/// It is the one persistent trace of the itinerary in the map-first shell —
/// hidden while the itinerary is empty, and it "hops" (a quick scale bump
/// echoing the brand's hop-arc logo, with a light haptic) whenever a stop is
/// added, which doubles as the add-confirmation moment. Tapping it opens the
/// itinerary sheet.
class ItineraryBadge extends StatefulWidget {
  const ItineraryBadge({
    required this.controller,
    required this.onTap,
    super.key,
  });

  final ItineraryController controller;
  final VoidCallback onTap;

  @override
  State<ItineraryBadge> createState() => _ItineraryBadgeState();
}

class _ItineraryBadgeState extends State<ItineraryBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  late final Animation<double> _hopScale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1,
        end: 1.22,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1.22,
        end: 1,
      ).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 60,
    ),
  ]).animate(_hop);

  late int _lastCount = widget.controller.value.length;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onItineraryChanged);
  }

  @override
  void didUpdateWidget(covariant ItineraryBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onItineraryChanged);
      widget.controller.addListener(_onItineraryChanged);
      _lastCount = widget.controller.value.length;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onItineraryChanged);
    _hop.dispose();
    super.dispose();
  }

  void _onItineraryChanged() {
    final count = widget.controller.value.length;
    if (count > _lastCount) {
      unawaited(_hop.forward(from: 0));
      if (!kIsWeb) unawaited(HapticFeedback.lightImpact());
    }
    _lastCount = count;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.controller.value.length;
    final visible = count > 0;

    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: AnimatedScale(
          scale: visible ? 1 : 0.7,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          child: ScaleTransition(
            scale: _hopScale,
            child: BayHopFrostedSurface(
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
                color: Colors.transparent,
                child: InkWell(
                  key: const ValueKey('itinerary-badge'),
                  borderRadius: BorderRadius.circular(999),
                  onTap: widget.onTap,
                  child: Tooltip(
                    message: 'Itinerary',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.bookmark_rounded,
                            size: 18,
                            color: BayHopColors.aiPurple,
                          ),
                          const SizedBox(width: 6),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            transitionBuilder: (child, animation) {
                              return FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: Tween(
                                    begin: const Offset(0, 0.6),
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: child,
                                ),
                              );
                            },
                            child: Text(
                              '$count',
                              key: ValueKey(count),
                              style: BayHopText.mono(
                                size: 14,
                                weight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
