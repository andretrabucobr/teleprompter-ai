# Build 37 — rolagem contínua por voz e correções de calibração

- Nemotron 320 ms preservado. Destaque imediato na última palavra reconhecida; não há replay artificial de palavras antigas.
- Ticker visual interpola somente para a linha reconhecida, com limite de velocidade, desaceleração e cancelamento por silêncio, pausa, busca ou arrasto manual. Não estima avanço textual.
- VAD energético: ignora zeros iniciais quando há evidência suficiente e reestima piso a partir de janelas persistentes de baixa variação; precisa de validação física para fala baixa e ruído alto.
- Recuperação de cauda exata de 3/4 palavras após lacunas, sem regressão automática; novas formas numéricas e siglas.
- Pré-carga iniciada antes da leitura do roteiro, deduplicação de pedidos; logs de espera por cache e carga fria.
- Diagnóstico registra correspondências, solicitações e pintura separadamente; pode haver palavras sem pintura individual quando o ASR entrega várias juntas. Logs incluem alvos e chegada da rolagem.
- Testes novos de VAD, recuperação, formas faladas e interpolação. Executar Flutter analyze/test e APK Android antes de validar no tablet.
