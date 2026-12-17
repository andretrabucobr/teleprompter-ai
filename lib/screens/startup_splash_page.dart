import 'package:flutter/material.dart';
import '../core/app_colors.dart';
import 'teleprompter_page.dart';

class StartupSplashPage extends StatelessWidget {
  const StartupSplashPage({super.key});

  @override
  Widget build(BuildContext context) => TeleprompterPage(
    startupBuilder: (status, skip) => StartupCover(status: status, skip: skip),
  );
}

class StartupCover extends StatelessWidget {
  const StartupCover({super.key, required this.status, required this.skip});
  final String status;
  final VoidCallback? skip;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.black,
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/branding/otst_logo.png',
              key: const ValueKey('startup-logo'), width: 290,
              height: MediaQuery.sizeOf(context).height * .25,
              fit: BoxFit.contain, semanticLabel: 'Logotipo Oitosete FlowText'),
            const SizedBox(height: 22),
            const SizedBox(width: 220, child: LinearProgressIndicator(
              color: AppColors.brand, backgroundColor: Color(0xFF30332B))),
            const SizedBox(height: 18),
            Semantics(liveRegion: true, child: Text(status, textAlign: TextAlign.center)),
            const SizedBox(height: 6),
            const Text('Microfone desligado', style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 12),
            if (skip != null)
              TextButton(onPressed: skip, child: const Text('Continuar enquanto prepara')),
          ]),
        ),
      ),
    ),
  );
}
