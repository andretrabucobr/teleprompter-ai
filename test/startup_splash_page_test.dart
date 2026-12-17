import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/screens/startup_splash_page.dart';

void main() {
  testWidgets('a abertura é preta e exibe a logo', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: StartupSplashPage()),
    );
    // O leitor já está montado atrás da abertura durante a pré-carga.
    // Verifique a superfície que contém a logo, não o Scaffold do leitor.
    final cover = find.byType(StartupCover);
    expect(cover, findsOneWidget);
    final logo = find.descendant(
      of: cover,
      matching: find.byKey(const ValueKey('startup-logo')),
    );
    expect(logo, findsOneWidget);
    final surface = find.ancestor(of: logo, matching: find.byType(Material)).first;
    expect(tester.widget<Material>(surface).color, Colors.black);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
