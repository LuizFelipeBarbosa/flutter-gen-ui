import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as json_value;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

/// A model-proposed itinerary diff that remains read-only until approved.
class ItineraryEditProposal extends StatelessWidget {
  const ItineraryEditProposal({
    required this.summary,
    required this.operations,
    required this.onAction,
    super.key,
  });

  factory ItineraryEditProposal.fromContext(CatalogItemContext context) {
    final json = json_value.map(context.data);
    return ItineraryEditProposal(
      summary: json_value.string(
        json['summary'],
        'Suggested changes to your itinerary.',
      ),
      operations: List.unmodifiable(
        json_value.strictMapList(json['operations']),
      ),
      onAction: (name, actionContext) {
        context.dispatchEvent(
          UserActionEvent(
            name: name,
            sourceComponentId: context.id,
            context: actionContext,
          ),
        );
      },
    );
  }

  /// Why the proposed edit improves the itinerary.
  final String summary;

  /// Raw generated operation objects, retained for dispatch at approval time.
  final List<JsonMap> operations;

  /// Dispatches the explicit approval action.
  final void Function(String actionName, JsonMap context) onAction;

  @override
  Widget build(BuildContext context) {
    final snapshot =
        ItineraryScope.maybeOf(context)?.value ?? const <ItineraryStop>[];
    final editResult = applyItineraryEditOperations(
      snapshot,
      itineraryEditOperationsFromJson(operations),
    );
    final disabled = snapshot.isEmpty || editResult.appliedCount == 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: bayHopCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const BayHopAiSpark(size: 30, radius: 9),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Suggested itinerary update',
                  style: BayHopText.display(size: 17),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            summary,
            style: BayHopText.body(color: BayHopColors.ink2, height: 1.35),
          ),
          const SizedBox(height: 14),
          if (disabled)
            const _DisabledProposalMessage()
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _ItineraryDiffColumn(
                    label: 'BEFORE',
                    stops: snapshot,
                    markedLocalIds: editResult.removedOrReplacedLocalIds,
                    strikeMarkedStops: true,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 30, 8, 0),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    size: 20,
                    color: BayHopColors.aiPurple,
                  ),
                ),
                Expanded(
                  child: _ItineraryDiffColumn(
                    label: 'AFTER',
                    stops: editResult.stops,
                    markedLocalIds: editResult.replacementLocalIds,
                    highlightMarkedStops: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => onAction('apply_itinerary_edits', {
                  'operations': operations,
                }),
                icon: const Icon(Icons.check_rounded),
                label: const Text('Apply changes'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DisabledProposalMessage extends StatelessWidget {
  const _DisabledProposalMessage();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: BayHopColors.chipBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: BayHopColors.muted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'These suggestions no longer match your itinerary',
              style: BayHopText.body(
                size: 13,
                color: BayHopColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItineraryDiffColumn extends StatelessWidget {
  const _ItineraryDiffColumn({
    required this.label,
    required this.stops,
    required this.markedLocalIds,
    this.strikeMarkedStops = false,
    this.highlightMarkedStops = false,
  });

  final String label;
  final List<ItineraryStop> stops;
  final Set<String> markedLocalIds;
  final bool strikeMarkedStops;
  final bool highlightMarkedStops;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: BayHopText.mono(
            size: 10,
            weight: FontWeight.w700,
            color: BayHopColors.faint,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 7),
        if (stops.isEmpty)
          Text(
            'No stops',
            style: BayHopText.body(size: 12, color: BayHopColors.muted),
          )
        else
          for (var index = 0; index < stops.length; index++)
            _DiffStopRow(
              index: index,
              stop: stops[index],
              struckThrough:
                  strikeMarkedStops &&
                  markedLocalIds.contains(stops[index].localId),
              highlighted:
                  highlightMarkedStops &&
                  markedLocalIds.contains(stops[index].localId),
            ),
      ],
    );
  }
}

class _DiffStopRow extends StatelessWidget {
  const _DiffStopRow({
    required this.index,
    required this.stop,
    required this.struckThrough,
    required this.highlighted,
  });

  final int index;
  final ItineraryStop stop;
  final bool struckThrough;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final title = Text(
      stop.title,
      style:
          BayHopText.body(
            size: 12.5,
            weight: highlighted ? FontWeight.w700 : FontWeight.w600,
            color: highlighted
                ? BayHopColors.aiPurple
                : struckThrough
                ? BayHopColors.muted
                : BayHopColors.ink2,
            height: 1.25,
          ).copyWith(
            decoration: struckThrough ? TextDecoration.lineThrough : null,
            decorationColor: BayHopColors.muted,
          ),
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: highlighted
            ? BayHopColors.aiPurple.withValues(alpha: 0.08)
            : BayHopColors.chipBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${index + 1}',
            style: BayHopText.mono(
              size: 10.5,
              color: highlighted ? BayHopColors.aiPurple : BayHopColors.faint,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(child: title),
        ],
      ),
    );
  }
}
