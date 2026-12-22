import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/app/theme/app_theme.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/presentation/widgets/chat_composer.dart';

void main() {
  testWidgets('enables send reactively with a 48px accessible target', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var sent = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ChatComposer(controller: controller, onSend: () => sent++),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Send message'), findsOneWidget);
    final button = find.byKey(ChatComposer.sendButtonKey);
    final size = tester.getSize(button);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));

    await tester.tap(button);
    await tester.pump();
    expect(sent, 0);

    controller.text = 'How do I submit my logbook?';
    await tester.pump();

    await tester.tap(button);
    await tester.pump();
    expect(sent, 1);
    semantics.dispose();
  });

  testWidgets('shows a labelled stop action while processing', (tester) async {
    final semantics = tester.ensureSemantics();
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var stopped = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ChatComposer(
            controller: controller,
            isProcessing: true,
            onStop: () => stopped++,
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Stop response'), findsOneWidget);
    await tester.tap(find.byKey(ChatComposer.sendButtonKey));
    await tester.pump();
    expect(stopped, 1);
    semantics.dispose();
  });
}
