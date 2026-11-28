# Build 36 — VAD adaptativo e alinhamento estável

Versão 0.10.0+36. Correção após o primeiro pipeline: 109 testes passaram, um falhou por salto indevido com palavra isolada.

- VAD por energia com calibração inicial de 240 ms e histerese de 300 ms. Não é um VAD neural; ruído e fala baixa precisam ser avaliados no aparelho.
- Âncora isolada não adjacente apenas antes da primeira confirmação, nos três primeiros termos, com cinco ou mais caracteres e ocorrência única no roteiro. Demais saltos exigem contexto.
- Busca contextual de até 40 palavras e proteção contra regressão visual no fluxo automático.
- Diagnóstico de hipótese, match e solicitação de destaque separados. O instante de pintura efetiva da tela é uma métrica distinta.
- Nemotron streaming_320 e PCM16 mono 16 kHz preservados.
- Exportações flowtext_build36_log.json e flowtext_build36_audio.wav.

A nova compilação e os testes Flutter devem ser executados antes da validação física. A correção não desativa nem afrouxa o teste que falhou.
