import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/screens/startup_splash_page.dart';

void main() {
  testWidgets('Abertura só libera a opção de avançar com o roteiro carregado', (tester) async {
    var skipped = false;
    Widget cover(VoidCallback? skip) => MaterialApp(
      home: StartupCover(status: 'Preparando reconhecimento de voz…', skip: skip),
    );
    await tester.pumpWidget(cover(null));
    expect(find.byKey(const ValueKey('startup-logo')), findsOneWidget);
    expect(find.text('Microfone desligado'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    await tester.pumpWidget(cover(() => skipped = true));
    await tester.tap(find.text('Continuar enquanto prepara'));
    expect(skipped, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
