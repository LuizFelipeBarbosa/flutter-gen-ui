import 'package:bayhop/explore/explore_sheet_content.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/shell/bayhop_mode.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/transit_sheet_content.dart';
import 'package:flutter/material.dart';

/// The one floating search pill over the map.
///
/// It serves whichever mode is active: hint text, suggestion dropdown, and
/// submit target all follow [mode]. Trailing affordance is a spinner while
/// generating, a clear button while there is text, and nothing otherwise.
class ShellSearchBar extends StatefulWidget {
  const ShellSearchBar({
    required this.controller,
    required this.mode,
    required this.isProcessing,
    required this.onSend,
    required this.onRouteSavedItinerary,
    required this.locationController,
    required this.itineraryController,
    super.key,
  });

  final TextEditingController controller;
  final BayHopMode mode;
  final bool isProcessing;
  final ValueChanged<String> onSend;
  final VoidCallback onRouteSavedItinerary;
  final UserLocationController locationController;
  final ItineraryController? itineraryController;

  @override
  State<ShellSearchBar> createState() => _ShellSearchBarState();
}

class _ShellSearchBarState extends State<ShellSearchBar> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onChanged);
    widget.controller.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant ShellSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onChanged);
      widget.controller.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    _focus
      ..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  void _onChanged() => setState(() {});

  void _pick(String query) {
    _focus.unfocus();
    widget.onSend(query);
  }

  void _pickAction(TransitIdleAction action) {
    _focus.unfocus();
    if (action.actionKey == 'route_saved_itinerary') {
      widget.onRouteSavedItinerary();
      return;
    }
    widget.onSend(action.query);
  }

  @override
  Widget build(BuildContext context) {
    final hint = widget.mode == BayHopMode.transit
        ? 'Where to?'
        : 'Explore food, views, vibes…';

    return TextFieldTapRegion(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BayHopFrostedSurface(
            borderRadius: const BorderRadius.all(Radius.circular(999)),
            blur: 18,
            opacity: 0.64,
            borderOpacity: 0.75,
            boxShadow: const [
              BoxShadow(
                color: Color(0x29121C26),
                blurRadius: 20,
                offset: Offset(0, 6),
              ),
              BoxShadow(
                color: Color(0x1A121C26),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
            child: SizedBox(
              height: 54,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 8, 0),
                child: Row(
                  children: [
                    const BayHopLogo(size: 23),
                    const SizedBox(width: 11),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('shell-search-field'),
                        controller: widget.controller,
                        focusNode: _focus,
                        enabled: !widget.isProcessing,
                        textInputAction: TextInputAction.search,
                        onSubmitted: _pick,
                        style: BayHopText.body(size: 16),
                        decoration: InputDecoration.collapsed(
                          hintText: hint,
                          hintStyle: BayHopText.body(
                            size: 16,
                            color: BayHopColors.muted,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _TrailingAffordance(
                      isProcessing: widget.isProcessing,
                      hasText: widget.controller.text.isNotEmpty,
                      onClear: widget.controller.clear,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_focus.hasFocus) ...[
            const SizedBox(height: 10),
            if (widget.mode == BayHopMode.transit)
              _TransitSuggestions(
                locationController: widget.locationController,
                itineraryController: widget.itineraryController,
                onPick: _pickAction,
              )
            else
              _ExploreSuggestions(onPick: _pick),
          ],
        ],
      ),
    );
  }
}

class _TrailingAffordance extends StatelessWidget {
  const _TrailingAffordance({
    required this.isProcessing,
    required this.hasText,
    required this.onClear,
  });

  final bool isProcessing;
  final bool hasText;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (isProcessing) {
      return const Padding(
        padding: EdgeInsets.all(10),
        child: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2.2),
        ),
      );
    }

    if (hasText) {
      return IconButton(
        tooltip: 'Clear',
        onPressed: onClear,
        icon: const Icon(
          Icons.close_rounded,
          size: 20,
          color: BayHopColors.muted,
        ),
      );
    }

    return const SizedBox(width: 10);
  }
}

class _TransitSuggestions extends StatelessWidget {
  const _TransitSuggestions({
    required this.locationController,
    required this.itineraryController,
    required this.onPick,
  });

  final UserLocationController locationController;
  final ItineraryController? itineraryController;
  final ValueChanged<TransitIdleAction> onPick;

  @override
  Widget build(BuildContext context) {
    return TransitIdleContentBuilder(
      locationController: locationController,
      itineraryController: itineraryController,
      builder: (context, content) {
        return _SuggestionsPanel(
          children: [
            for (final action in content.actions)
              TransitIdleActionTile(
                key: ValueKey('search-suggestion-${action.actionKey}'),
                action: action,
                onTap: () => onPick(action),
              ),
          ],
        );
      },
    );
  }
}

class _ExploreSuggestions extends StatelessWidget {
  const _ExploreSuggestions({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return _SuggestionsPanel(
      label: 'TRY EXPLORING',
      children: [
        for (final suggestion in exploreStarterSuggestions)
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: ValueKey(
                'search-suggestion-explore-'
                '${exploreStarterSuggestions.indexOf(suggestion)}',
              ),
              borderRadius: BorderRadius.circular(15),
              onTap: () => onPick(suggestion.title),
              child: Padding(
                padding: const EdgeInsets.all(11),
                child: Row(
                  children: [
                    Container(
                      width: BayHopResponsive.actionIconBoxFor(context),
                      height: BayHopResponsive.actionIconBoxFor(context),
                      decoration: BoxDecoration(
                        color: const Color(0x22A855F7),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        size: 18,
                        color: BayHopColors.aiPurple,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        suggestion.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BayHopText.body(
                          size: 14.5,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SuggestionsPanel extends StatelessWidget {
  const _SuggestionsPanel({
    required this.children,
    this.label = 'TRY ASKING',
  });

  final List<Widget> children;
  final String label;

  @override
  Widget build(BuildContext context) {
    return BayHopFrostedSurface(
      opacity: 0.9,
      boxShadow: const [
        BoxShadow(
          color: Color(0x33121C26),
          blurRadius: 36,
          offset: Offset(0, 14),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Row(
                children: [
                  const BayHopWordmark(
                    markSize: 20,
                    fontSize: 16,
                    gap: 9,
                  ),
                  const Spacer(),
                  Text(
                    label,
                    style: BayHopText.body(
                      size: 10.5,
                      weight: FontWeight.w700,
                      color: BayHopColors.faint,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}
