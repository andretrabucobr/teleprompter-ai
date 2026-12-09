import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/core/asr_word_timing.dart';
import 'package:teleprompter_ai/core/contextual_script_tracker.dart';

List<AsrWordTiming> timed(String text) => text.split(' ').asMap().entries.map((e) =>
  AsrWordTiming(text: e.value, startSeconds: e.key * .15,
    endSeconds: e.key * .15 + .1, tokenCount: 1)).toList();

void main() {
  test('Build43: E a ASR is contextual IA plus exact ASR', () {
    final tracker = ContextualScriptTracker('nomes IA ASR PCM Android', anchor: 0, highlight: 0);
    final result = tracker.acceptTimedWords(timed('E a ASR'), isFinal: true, allowRewind: false);
    expect(result.state.confirmed, 2);
    expect(result.matches.map((m) => m.index), [1, 2]);
    expect(result.matches.first.recognizedText, 'E a');
  });

  test('ambiguous IA alias alone cannot advance', () {
    final tracker = ContextualScriptTracker('nomes IA ASR PCM Android', anchor: 0, highlight: 0);
    expect(tracker.acceptTimedWords(timed('e a'), isFinal: true, allowRewind: false).state.confirmed, 0);
  });

  test('Build43: FlowText variant follows exact context', () {
    final tracker = ContextualScriptTracker('Android iOS e FlowText');
    final result = tracker.acceptTimedWords(timed('Android iOS e Flutext'), isFinal: true, allowRewind: false);
    expect(result.state.confirmed, 3);
    expect(result.matches.last.recognizedText, 'Flutext');
  });

  test('brand variant alone cannot become a distant anchor', () {
    final tracker = ContextualScriptTracker('Hoje vamos falar sobre FlowText depois');
    expect(tracker.acceptTimedWords(timed('Flutext'), isFinal: false, allowRewind: false).state.highlight, -1);
  });

  test('three omitted function words bridge only with three exact words', () {
    final tracker = ContextualScriptTracker('começo de do da leitura fica clara agora');
    final result = tracker.acceptTimedWords(timed('começo leitura fica clara'), isFinal: true, allowRewind: false);
    expect(result.state.confirmed, 6);
    expect(result.matches.map((m) => m.index), [0, 4, 5, 6]);
  });

  test('short gap without enough following evidence does not skip', () {
    final tracker = ContextualScriptTracker('começo de do da leitura fica clara agora');
    expect(tracker.acceptTimedWords(timed('começo leitura'), isFinal: false, allowRewind: false).state.highlight, 0);
  });
}
