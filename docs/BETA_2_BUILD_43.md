# Build 43 — laboratório ASR e preparação segura

Base: Build 42 aprovada em campo e CI (f0711986be6747ef8e6f1e0fb78f877f2b9d917e).
Sem alteração do alinhador, motor 320 ms, parâmetros de decode, rolagem, câmera e persistência de leitura.

- Após memory_pressure, preload especulativo aguarda 30 s. Play explícito passa direto; nunca manter cache idle contra pressão de memória.
- Silero VAD experimental: usa asset oficial do sherpa-onnx, um thread, somente no diagnóstico com áudio. Roda em shadow dentro do isolate ASR e registra status/transições/custo. Não controla cursor, endpoint, áudio nem gate. O VAD de energia continua sendo autoridade. Se asset indisponível, fallback.
- O download do Silero é opcional, usa HTTPS oficial e registra SHA256; não há hash fixado nesta revisão. Instalação offline não faz download adicional.
- Laboratório local em scripts/asr_lab.py. Não envia roteiro, gravações ou hipóteses ao GitHub. Dependência somente para redecode: numpy e sherpa-onnx compatível (1.13.8). Reconstitua o encoder a partir das partes verificadas ou use os arquivos ONNX extraídos do modelo oficial 320 ms.
- Trace: python scripts/asr_lab.py trace /caminho/flowtext_build42_log.json --output relatorio.json
- Replay: python scripts/asr_lab.py redecode /caminho/audio.wav --model /caminho/modelo --blank 0 0.5 0.75 --threads 4 --output replay.json
- Replay desktop não reproduz o gate móvel, política de endpoint vazio, cursor, pausas/seek ou latência de dispositivo; compare as mesmas capturas com referência transcrita e medida de tempo de palavra. Ainda não é WER nem benchmark acústico validado no tablet.
- O teste de campo mede custo do Silero, falsos positivos em silêncio e fila ASR. Se houver regressão, não ativar VAD como autoridade.
- A contextualização/hotwords e siglas no decoder devem ser promovidas somente depois de comparação controlada; não alteradas nesta revisão.
- Diagnósticos da 42 ficam no diretório anterior. Exporte antes de atualizar; a 43 usa seu próprio diretório.
