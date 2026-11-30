# Build 38

- Corrige bloqueio da repetição próxima de uma âncora monotônica com três palavras exatas; mantém ambiguidade distante protegida.
- Uma hipótese final cumulativa em até 1,8 s de pausa pode completar o destaque adjacente sem mover a tela. Uma por pausa.
- VAD streaming: hangover 440 ms em vez de 300 ms. O movimento continua condicionado à fala e ao ASR.
- Interpolação aprovada mantida, com constante temporal moderadamente menor dependente da distância.
- Reativação sintética do cache antes de abrir microfone: mede o custo separadamente; pode aumentar o tempo Play→microfone, não garante menor latência total. Relógio de sessão do worker reiniciado no reset.
- Testes de regressão para repetição, final tardio e rolagem. Testar Flutter e dispositivo.
