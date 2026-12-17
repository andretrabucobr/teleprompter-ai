import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/services/speech_follow_service.dart';

void main() {
  test('Parar informa o estado, mas descartar não notifica a tela desmontada', () async {
    final statuses = <String>[];
    final service = SpeechFollowService(
      onTranscript: (_, _) => fail('Transcrição inesperada'),
      onStatus: statuses.add,
      onError: (message) => fail(message),
    );
    await service.stop();
    expect(statuses, ['parado']);
    statuses.clear();
    await service.dispose();
    await service.dispose();
    expect(statuses, isEmpty);
    expect(await service.start(), isFalse);
  });
}
