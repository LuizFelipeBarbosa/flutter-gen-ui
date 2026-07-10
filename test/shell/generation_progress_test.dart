import 'package:bayhop/shell/generation_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('generationPhaseFor', () {
    test('returns Thinking for empty and whitespace-only responses', () {
      expect(generationPhaseFor(''), 'Thinking…');
      expect(generationPhaseFor('  \n\t'), 'Thinking…');
    });

    test('returns Thinking before createSurface appears', () {
      expect(
        generationPhaseFor(
          'Here is your answer: the 22 bus is not running today.',
        ),
        'Thinking…',
      );
    });

    test('returns Designing when createSurface has no component', () {
      expect(
        generationPhaseFor('prefix createSurface suffix'),
        'Designing your cards…',
      );
    });

    test('returns Building card 1 for one component', () {
      expect(
        generationPhaseFor('createSurface filler "component"'),
        'Building card 1…',
      );
    });

    test('counts multiple component occurrences', () {
      expect(
        generationPhaseFor(
          'createSurface "component" filler "component" filler "component"',
        ),
        'Building card 3…',
      );
    });
  });

  testWidgets('updates the phase while preserving its child', (tester) async {
    final liveResponse = ValueNotifier<String>('');
    addTearDown(liveResponse.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GenerationProgress(
            liveResponse: liveResponse,
            child: const Text('skeleton'),
          ),
        ),
      ),
    );

    expect(find.text('Thinking…'), findsOneWidget);
    expect(find.text('skeleton'), findsOneWidget);

    liveResponse.value = 'prefix createSurface suffix';
    await tester.pump();

    expect(find.text('Thinking…'), findsNothing);
    expect(find.text('Designing your cards…'), findsOneWidget);
    expect(find.text('skeleton'), findsOneWidget);

    liveResponse.value = 'createSurface filler "component"';
    await tester.pump();

    expect(find.text('Designing your cards…'), findsNothing);
    expect(find.text('Building card 1…'), findsOneWidget);
    expect(find.text('skeleton'), findsOneWidget);
  });
}
