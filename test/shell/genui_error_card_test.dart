import 'package:bayhop/conversation.dart';
import 'package:bayhop/shell/genui_error_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('config error explains the missing key without retry', (
    tester,
  ) async {
    const message =
        'Missing INCEPTION_API_KEY. Run Flutter with '
        '--dart-define=INCEPTION_API_KEY=your_key_here.';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GenUiErrorCard(
            error: GenUiTurnError(
              kind: GenUiTurnErrorKind.config,
              message: message,
            ),
            onRetry: _doNothing,
          ),
        ),
      ),
    );

    expect(find.text('Missing API key'), findsOneWidget);
    expect(find.byKey(const ValueKey('genui-error-retry')), findsNothing);
    expect(find.text(message), findsOneWidget);
  });
}

void _doNothing() {}
