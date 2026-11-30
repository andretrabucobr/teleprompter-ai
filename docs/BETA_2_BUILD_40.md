# Build 40 — experimento ASR

- Base: Build 39. Alinhador, rolagem, VAD visual, renderização e cores intactos.
- Revisão do WAV 39: pico 0,763 da escala, sem amostras acima de 0,99; RMS de blocos de 20 ms com RMS > 0,025: mediana 0,086. Sem alteração de ganho, normalização, supressão de ruído ou áudio WAV.
- sherpa_onnx 1.13.8: greedy_search preservado, blankPenalty 0,5 (antes 0). O decoder transducer suporta penalidade de blank; é experimental, pode aumentar inserções.
- Endpoint sem texto: regra de silêncio passa de 2,4 para 8 s; proteção adicional limitada quando sinal PCM recente acima de RMS 0,020. Endpoints com texto e regra de 0,9 s mantidos; limite geral do reconhecedor permanece padrão. Registra decisões de endpoint por segmento.
- Corrige audio_end_ms de cada frame de 50 ms no diagnóstico, incluindo callbacks de 100 ms. A fila e os bytes de áudio não mudam.
- Cache: preparação em paralelo com permissão no Play quando necessário. Liberação por memória/background preservada. Mede permissão separadamente.
- Contextualização por hotwords não ativada: exige avaliação de beam search, vocabulário e custo de CPU. Não injeta roteiro no resultado ASR.
- Cinco testes unitários para proteção de endpoint. Comparar reconhecimento, inserções, latência, RTF, fila, início e pausas no mesmo roteiro. Não assumir causalidade da omissão inicial sem evidência de endpoint. Executar Flutter analyze/test e APK.
