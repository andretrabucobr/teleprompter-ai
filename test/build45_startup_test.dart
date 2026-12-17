import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/screens/startup_splash_page.dart';

void main() {
  testWidgets('Abertura exibe só a logo e a barra animada, sem textos ou botões', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: StartupCover()));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('startup-logo')), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, isNull);
    expect(find.byType(Text), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
