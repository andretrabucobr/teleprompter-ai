import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/core/asr_word_timing.dart';
import 'package:teleprompter_ai/core/contextual_script_tracker.dart';

// Trechos reais dos logs 38, 39 e 40. Tokens mantidos conforme ASR;
// relógio sintético monotônico: testa decodificação e alinhamento, não latência.
const script = 'Teste de início. Hoje eu vou ler este roteiro do começo ao fim, em voz natural, sem acelerar e sem soletrar as palavras. '
    'A primeira frase precisa ser reconhecida desde a palavra hoje. O destaque deve acompanhar cada palavra na ordem em que eu falar. '
    'Agora vou repetir uma frase: a leitura precisa ser clara e o resultado precisa ser claro. A leitura precisa ser clara e o resultado precisa ser claro. '
    'Vamos testar palavras curtas: eu, tu, nós, vocês, de, do, da, em, com, sem, por e para. Eu quero ler cada palavra com calma. Eu quero ver cada palavra com calma. '
    'Vamos testar números: são 3 etapas, 25 minutos, 2 salas e 16 tarefas. A reunião começa às 9 horas e termina às 17 horas. '
    'Agora as siglas e os nomes: IA, ASR, PCM, Android, iOS e FlowText. A equipe vai comparar o áudio original com o texto reconhecido. '
    'Esta frase tem palavras parecidas: casa, caso, coisa, causa e caça. Agora vou trocar apenas uma palavra: o texto está claro. O texto está correto. '
    'Agora vou fazer uma pausa de três segundos. '
    'Voltei. Vou continuar exatamente do ponto em que parei. Não vou repetir o início. '
    'A ideia é simples, mas precisa funcionar de forma precisa. A ideia é simples, mas precisa funcionar de forma precisa. '
    'Para terminar, agradeço a atenção. Este foi o teste completo de reconhecimento e alinhamento.';

TimedTrackingUpdate replay(ContextualScriptTracker tracker, List<String> tokens, {bool finalResult = false, bool silence = false}) {
  final words = SentencePieceWordDecoder.decode(
    tokens, List<double>.generate(tokens.length, (i) => i * .08),
  );
  return tracker.acceptTimedWords(words,
    isFinal: finalResult, adjacentOnly: silence, allowRewind: false);
}

void main() {
  test('Build 38: duas frases Eu quero, final expandida', () {
    final t = ContextualScriptTracker(script, anchor: 75, highlight: 75);
    const prefix = [' ', ' Eu', ' que', 'ro', ' ', 'ler', ' ', 'ca', 'da', ' pa', 'la', 'v', 'ra'];
    const later = [...prefix, ' com', ' c', 'al', 'ma', ' eu', ' que', 'ro', ' ver', ' ', 'ca', 'da', ' pa', 'la', 'v', 'ra'];
    expect(replay(t, prefix).state.highlight, 93);
    expect(replay(t, later).state.highlight, 100);
    final end = replay(t, [...later, ' com', ' c', 'al', 'ma'], finalResult: true);
    expect(end.state.confirmed, 102);
    expect(end.state.display, 102);
  });

  test('Build 39: duas frases precedidas de E para permanecem corretas', () {
    final t = ContextualScriptTracker(script, anchor: 79, highlight: 79);
    const prefix = [' E', ' para', ' eu', ' que', 'ro', ' ', 'ler', ' ', 'ca', 'da', ' pa', 'la', 'v', 'ra', ' com', ' c', 'al', 'ma'];
    const later = [...prefix, ' eu', ' que', 'ro', ' ver', ' ', 'ca', 'da', ' pa', 'la', 'v', 'ra', ' com', ' c', 'al', 'ma'];
    expect(replay(t, prefix).state.highlight, 95);
    expect(replay(t, later).state.highlight, 102);
    expect(replay(t, later, finalResult: true).state.confirmed, 102);
  });

  test('Build 40: parcial durante silêncio preserva evidência do horário', () {
    final t = ContextualScriptTracker(script, anchor: 115, highlight: 115);
    const prefix = [' A', ' ', 're', 'u', 'ni', 'ão', ' come', 'ça', ' à', 's', ' ', 'no', 've', ' ', 'e', ' t', 'er', 'mi', 'na', ' à', 's'];
    expect(replay(t, prefix).state.highlight, 124);
    replay(t, [...prefix, ' de', 'za', 'sse']);
    const full = [...prefix, ' de', 'za', 'sse', 'te'];
    expect(replay(t, full, silence: true).state.highlight, 125);
    final end = replay(t, full, silence: true, finalResult: true);
    expect(end.state.confirmed, 125);
    expect(end.state.display, 125);
    // O ASR não pronunciou/reconheceu horas: não confirmar 126.
  });

  test('Build 40: texto está correto, final contextual chega em silêncio', () {
    final t = ContextualScriptTracker(script, anchor: 167, highlight: 167);
    const prefix = [' ', ' Este', ' está', ' c', 'lar', 'o', ' ', 'o', ' ', 'text', 'o', ' está'];
    expect(replay(t, prefix).state.highlight, 174);
    const full = [...prefix, ' c', 'or', 're', 'to'];
    expect(replay(t, full, silence: true).state.highlight, 175);
    final end = replay(t, full, silence: true, finalResult: true);
    expect(end.state.confirmed, 175);
    expect(end.state.display, 175);
  });

  test('Build 40: última palavra alinhamento deve ser consumida', () {
    final t = ContextualScriptTracker(script, anchor: 217, highlight: 217);
    const prefix = [' ', ' T', 'er', 'mi', 'n', 'ar', ' ', 'a', 'gra', 'de', 'ço', ' ', 'a', ' at', 'en', 'ção', ' este', ' foi', ' um', ' t', 'este', ' comp', 'le', 'to', ' de', ' ', 're', 'co', 'nh', 'e', 'ci', 'mento', ' ', 'e', ' ', 'ali'];
    expect(replay(t, prefix).state.highlight, 230);
    const full = [...prefix, 'nha', 'mento'];
    expect(replay(t, full, silence: true).state.highlight, 231);
    final end = replay(t, full, silence: true, finalResult: true);
    expect(end.state.confirmed, 231);
    expect(end.state.display, 231);
  });

  test('revisão que remove a evidência não confirma posição só pintada', () {
    final t = ContextualScriptTracker('Hoje vamos gravar um vídeo novo', anchor: 0, highlight: 0);
    expect(replay(t, [' gravar', ' um', ' vídeo']).state.highlight, 4);
    final end = replay(t, [' ruído'], finalResult: true, silence: true);
    expect(end.state.confirmed, 0);
    expect(end.state.display, 4);
  });

  test('busca manual elimina evidência temporária', () {
    final t = ContextualScriptTracker('Hoje vamos gravar um vídeo novo', anchor: 0, highlight: 0);
    replay(t, [' gravar', ' um', ' vídeo']);
    t.seek(0, highlight: 0);
    final end = replay(t, [' gravar', ' um', ' vídeo'], silence: true, finalResult: true);
    expect(end.state.confirmed, 0);
  });
}
