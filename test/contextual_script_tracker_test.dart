import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/core/asr_word_timing.dart';
import 'package:teleprompter_ai/core/contextual_script_tracker.dart';

void main() {
  test('primeira palavra curta e parcial revisável', () {
    final t = ContextualScriptTracker('A casa fica bonita');
    expect(t.accept('a', isFinal: false).highlight, 0);
    expect(t.state.confirmed, -1);
    expect(t.accept('a casa', isFinal: false).highlight, 1);
    expect(t.accept('a coisa', isFinal: false).highlight, 0);
    expect(t.accept('a casa', isFinal: true).confirmed, 1);
    expect(t.accept('fica', isFinal: false).highlight, 2);
  });
  test('final duplicada não consome repetição', () {
    final t = ContextualScriptTracker('vai vai agora');
    expect(t.accept('vai', isFinal: false).highlight, 0);
    expect(t.accept('vai', isFinal: true).confirmed, 0);
    expect(t.accept('vai', isFinal: true).confirmed, 0);
    expect(t.accept('vai', isFinal: false).highlight, 1);
  });
  test('número e sigla preservam posição visual', () {
    final t = ContextualScriptTracker('NR10 e 25');
    expect(t.accept('ene erre dez', isFinal: false).highlight, 0);
    expect(t.accept('ene erre dez e vinte e cinco', isFinal: true).confirmed, 2);
  });
  test('releitura inequívoca', () {
    final t = ContextualScriptTracker('céu azul ilumina montanhas distantes hoje vamos gravar', anchor: 7, highlight: 7);
    expect(t.accept('céu azul ilumina montanhas', isFinal: false).highlight, 3);
  });
  test('regressão real build 26: título omitido e parciais crescentes', () {
    final t = ContextualScriptTracker('Bem-vindo ao Oitosete FlowText! Este texto pode acompanhar sua fala, ou avançar em velocidade fixa.');
    final partials = <String, int>{
      'Este texto': 5,
      'Este texto pode': 6,
      'Este texto pode acompanhar': 7,
      'Este texto pode acompanhar sua fala': 9,
      'Este texto pode acompanhar sua fala ou a': 10,
      'Este texto pode acompanhar sua fala ou avançar em': 12,
      'Este texto pode acompanhar sua fala ou avançar em velocidade': 13,
      'Este texto pode acompanhar sua fala ou avançar em velocidade fixa': 14,
    };
    for (final entry in partials.entries) {
      expect(t.accept(entry.key, isFinal: false).highlight, entry.value, reason: entry.key);
    }
    expect(t.accept(partials.keys.last, isFinal: true).confirmed, 14);
  });
  test('prefixo curto repetido não reposiciona sem desambiguação', () {
    final t = ContextualScriptTracker('Título principal este texto azul este texto verde');
    expect(t.accept('este texto', isFinal: false).highlight, -1);
    expect(t.accept('este texto verde', isFinal: false).highlight, 7);
  });
  test('omite palavras no meio após estabelecer âncora exata', () {
    final t = ContextualScriptTracker('hoje vamos agora apresentar nosso projeto');
    expect(t.accept('hoje apresentar nosso', isFinal: false).highlight, 4);
    expect(t.accept('hoje apresentar nosso projeto', isFinal: true).confirmed, 5);
  });
  test('prefixo inicial único aceita omissão de duas palavras', () {
    final t = ContextualScriptTracker('título principal este texto azul');
    expect(t.accept('este texto', isFinal: false).highlight, 3);
    expect(t.accept('este texto azul', isFinal: true).confirmed, 4);
  });
  test('log build 27: retomada do início com cursor no segundo parágrafo', () {
    final t = ContextualScriptTracker(
      'Olá bom dia Hoje eu vou falar com você sobre um novo projeto A ideia é simples',
      anchor: 12);
    expect(t.accept('Olá', isFinal: false).highlight, -1);
    expect(t.accept('Olá bom dia', isFinal: false).highlight, 2);
    expect(t.accept('Olá bom dia hoje eu vou', isFinal: false).highlight, 5);
    expect(t.accept('Olá bom dia hoje eu vou falar com você sobre um novo projeto', isFinal: false).highlight, 12);
    expect(t.accept('Olá bom dia hoje eu vou falar com você sobre um novo projeto', isFinal: true).confirmed, 12);
  });
  test('log build 27: uma substituição antes de número não paralisa o cursor', () {
    final t = ContextualScriptTracker('Temos 3 etapas e 25 minutos para apresentar a proposta');
    expect(t.accept('Temos três etapas de vinte e cinco minutos', isFinal: false).highlight, 5);
    expect(t.accept('Temos três etapas de vinte e cinco minutos para apresentar a proposta', isFinal: true).confirmed, 9);
  });
  test('log build 27: recupera após substituição de ler por olhar', () {
    final t = ContextualScriptTracker('Eu quero ler cada palavra com calma');
    expect(t.accept('Eu quero olhar cada palavra', isFinal: false).highlight, 4);
    expect(t.accept('Eu quero olhar cada palavra com calma', isFinal: true).confirmed, 6);
  });
  test('palavra longa única recupera o primeiro destaque sem esperar frase', () {
    final t = ContextualScriptTracker(
      'Teste de início. Hoje eu vou ler este roteiro do começo ao fim em voz natural',
    );
    final first = t.accept('início', isFinal: false, allowRewind: false);
    expect(first.highlight, 2);
    expect(first.confirmed, -1);
    expect(t.accept('início', isFinal: true, allowRewind: false).confirmed, 2);
    expect(t.accept('Hoje', isFinal: false, allowRewind: false).highlight, 3);
  });

  test('busca contextual encontra trecho mais de oito palavras após a âncora', () {
    final script = [
      'abertura',
      ...List.generate(200, (i) => 'termo${i.toString().padLeft(3, "0")}'),
    ].join(' ');
    final t = ContextualScriptTracker(script, anchor: 127);
    final update = t.accept(
      'termo140 termo141 termo142 termo143',
      isFinal: false,
      allowRewind: false,
    );
    expect(update.highlight, 144);
  });

  test('cursor automático não regride em revisão parcial de frase repetida', () {
    const script =
        'A ideia é simples mas precisa funcionar de forma precisa. '
        'A ideia é simples mas precisa funcionar de forma precisa.';
    final t = ContextualScriptTracker(script, anchor: 9, highlight: 9);
    final first = t.accept('A ideia é simples', isFinal: false, allowRewind: false);
    expect(first.highlight, 13);
    final revised = t.accept('ideia é simples', isFinal: false, allowRewind: false);
    expect(revised.highlight, 13);
    final extended = t.accept(
      'A ideia é simples mas precisa funcionar',
      isFinal: false,
      allowRewind: false,
    );
    expect(extended.highlight, 16);
  });

  test('alinhamento temporizado só devolve palavras novas após revisão', () {
    const script =
        'A ideia é simples mas precisa funcionar de forma precisa. '
        'A ideia é simples mas precisa funcionar de forma precisa.';
    final t = ContextualScriptTracker(script, anchor: 9, highlight: 9);
    final first = t.acceptTimedWords([
      const AsrWordTiming(text: 'A', startSeconds: 0, endSeconds: .1, tokenCount: 1),
      const AsrWordTiming(text: 'ideia', startSeconds: .1, endSeconds: .3, tokenCount: 1),
      const AsrWordTiming(text: 'é', startSeconds: .3, endSeconds: .4, tokenCount: 1),
      const AsrWordTiming(text: 'simples', startSeconds: .4, endSeconds: .7, tokenCount: 1),
    ], isFinal: false, allowRewind: false);
    expect(first.state.highlight, 13);
    expect(first.matches.map((match) => match.index), [10, 11, 12, 13]);

    final revised = t.acceptTimedWords([
      const AsrWordTiming(text: 'ideia', startSeconds: .1, endSeconds: .3, tokenCount: 1),
      const AsrWordTiming(text: 'é', startSeconds: .3, endSeconds: .4, tokenCount: 1),
      const AsrWordTiming(text: 'simples', startSeconds: .4, endSeconds: .7, tokenCount: 1),
    ], isFinal: false, allowRewind: false);
    expect(revised.state.highlight, 13);
    expect(revised.revised, isTrue);
    expect(revised.matches, isEmpty);
  });

  test('palavra única temporizada preserva posição e tempo', () {
    final t = ContextualScriptTracker(
      'Teste de início. Hoje eu vou ler este roteiro do começo ao fim',
    );
    final first = t.acceptTimedWords([
      const AsrWordTiming(
        text: 'início',
        startSeconds: 0,
        endSeconds: .42,
        tokenCount: 2,
      ),
    ], isFinal: false, allowRewind: false);
    expect(first.state.highlight, 2);
    expect(first.matches.map((match) => match.index), [2]);
    expect(first.matches.single.startSeconds, 0);
    expect(first.matches.single.endSeconds, .42);
  });

  test('sem avanço por palavra fora de contexto', () {
    final t = ContextualScriptTracker('a casa fica bonita');
    expect(t.accept('bonita', isFinal: false).highlight, -1);
    expect(t.accept('bonita', isFinal: true).confirmed, -1);
  });

  test('palavra distante isolada não ancora no fluxo sem retorno', () {
    final t = ContextualScriptTracker('a casa fica bonita');
    expect(t.accept('bonita', isFinal: false, allowRewind: false).highlight, -1);
    final result = t.acceptTimedWords([
      const AsrWordTiming(text: 'bonita', startSeconds: 0, endSeconds: .2, tokenCount: 1),
    ], isFinal: false, allowRewind: false);
    expect(result.state.highlight, -1);
    expect(result.matches, isEmpty);
  });

  test('palavra da abertura repetida não permite salto isolado', () {
    final t = ContextualScriptTracker('Teste de início hoje temos outro início');
    expect(t.accept('início', isFinal: false, allowRewind: false).highlight, -1);
  });

  test('depois da abertura salto isolado exige contexto', () {
    final t = ContextualScriptTracker('Hoje vamos apresentar um projeto importante', anchor: 1, highlight: 1);
    expect(t.accept('projeto', isFinal: false, allowRewind: false).highlight, 1);
    expect(t.accept('projeto importante', isFinal: false, allowRewind: false).highlight, 5);
  });
  test('recupera cauda única após lacuna extensa sem retrocesso', () {
    final t = ContextualScriptTracker('Hoje eu vou ler este roteiro com calma agora vamos gravar');
    final heard = ['Hoje', 'calma', 'agora', 'vamos', 'gravar'];
    final update = t.acceptTimedWords(
      heard.map((word) => AsrWordTiming(text: word, startSeconds: 0, endSeconds: .1, tokenCount: 1)).toList(),
      isFinal: false, allowRewind: false,
    );
    expect(update.state.highlight, 10);
    expect(update.matches.map((m) => m.index), [0, 7, 8, 9, 10]);
  });
  test('número feminino e siglas técnicas aceitam formas faladas', () {
    final t = ContextualScriptTracker('2 salas PCM e ASR');
    expect(t.accept('duas salas pe ce eme e a esse erre', isFinal: true).confirmed, 4);
  });

  test('Build37: repetição próxima após duas palavras omitidas', () {
    final t = ContextualScriptTracker(
      'Não vou repetir o início A ideia é simples mas precisa funcionar de forma precisa A ideia é simples mas precisa funcionar de forma precisa',
      anchor: 2, highlight: 2,
    );
    List<AsrWordTiming> timed(String text) => text.split(' ').map((w) =>
      AsrWordTiming(text: w, startSeconds: 0, endSeconds: .1, tokenCount: 1)).toList();
    expect(t.acceptTimedWords(timed('A ideia'), isFinal: false, allowRewind: false).state.highlight, 2);
    expect(t.acceptTimedWords(timed('A ideia é'), isFinal: false, allowRewind: false).state.highlight, 7);
    expect(t.acceptTimedWords(timed('A ideia é simples mas precisa funcionar de forma simples'), isFinal: true, allowRewind: false).state.confirmed, 13);
    expect(t.acceptTimedWords(timed('A ideia é simples'), isFinal: false, allowRewind: false).state.highlight, 18);
  });
  test('repetição distante não permite salto ambíguo mesmo com três palavras', () {
    final t = ContextualScriptTracker('um dois tres quatro cinco seis A ideia é simples A ideia é simples', anchor: 0, highlight: 0);
    expect(t.accept('A ideia é', isFinal: false, allowRewind: false).highlight, 0);
  });

  test('Build38: eu da lista não sequestra as duas frases seguintes', () {
    final t = ContextualScriptTracker(
      'curtas eu tu nós vocês de do da em com sem por e para Eu quero ler cada palavra com calma Eu quero ver cada palavra com calma Vamos testar números',
      anchor: 0, highlight: 0,
    );
    List<AsrWordTiming> timed(String s) => s.split(' ').map((w) =>
      AsrWordTiming(text: w, startSeconds: 0, endSeconds: .1, tokenCount: 1)).toList();
    const phrase = 'Eu quero ler cada palavra com calma Eu quero ver cada palavra com calma';
    final partial = t.acceptTimedWords(timed(phrase), isFinal: false, allowRewind: false);
    expect(partial.state.highlight, 27);
    final ending = t.acceptTimedWords(timed(phrase), isFinal: true, allowRewind: false);
    expect(ending.state.confirmed, 27);
    expect(ending.state.display, 27);
    expect(t.acceptTimedWords(timed('Vamos testar'), isFinal: false, allowRewind: false).state.highlight, 29);
  });
  test('Build38: final adjacente no silêncio preserva o caminho contextual da parcial', () {
    final t = ContextualScriptTracker('curtas eu tu nós vocês de do da', anchor: 0, highlight: 0);
    final words = ['tu', 'nós', 'vocês'].map((w) =>
      AsrWordTiming(text: w, startSeconds: 0, endSeconds: .1, tokenCount: 1)).toList();
    expect(t.acceptTimedWords(words, isFinal: false, allowRewind: false).state.highlight, 4);
    final result = t.acceptTimedWords(words, isFinal: true, adjacentOnly: true, allowRewind: false);
    expect(result.state.confirmed, 4);
    expect(result.state.display, 4);
  });
  test('Build38: cauda única após palavra reconhecida incorretamente', () {
    final t = ContextualScriptTracker('vocês de do da em com sem por e para Eu quero', anchor: 0, highlight: 0);
    final words = ['Cem', 'por', 'e', 'para'].map((w) =>
      AsrWordTiming(text: w, startSeconds: 0, endSeconds: .1, tokenCount: 1)).toList();
    expect(t.acceptTimedWords(words, isFinal: true, allowRewind: false).state.confirmed, 9);
  });
  test('busca manual apaga caminho de uma parcial antiga', () {
    final t = ContextualScriptTracker('um dois tres quatro cinco seis');
    final words = ['um', 'dois', 'tres'].map((w) =>
      AsrWordTiming(text: w, startSeconds: 0, endSeconds: .1, tokenCount: 1)).toList();
    t.acceptTimedWords(words, isFinal: false, allowRewind: false);
    t.seek(4);
    expect(t.acceptTimedWords(words, isFinal: true, adjacentOnly: true, allowRewind: false).state.confirmed, 4);
  });

}
