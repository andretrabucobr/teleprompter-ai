# Build 42 — estabilidade Android

- Build 41 preservada. Nenhuma alteração no Nemotron, VAD, alinhador ou animação.
- Manifesto gerado em CI: MainActivity singleTask, afinidade padrão do pacote, onNewIntent mantém Activity existente. A causa original no Samsung ainda precisa ser reproduzida.
- Checkpoint local atômico a cada 2 s e ao minimizar: roteiro, posição, destaque, fonte, espelhamento, modo e offset. Restaura automaticamente pausado; Play é manual. A última posição visual reconhecida serve como âncora de uma nova sessão.
- Diagnóstico opt-in em diretório privado persistente, JSON e WAV com cabeçalho atualizado. Recupera último checkpoint e permite continuar capturando após Play explícito; relógio diagnóstico sinaliza descontinuidade entre processos. Dados posteriores ao último checkpoint podem ser perdidos se houver encerramento abrupto.
- Solicitação inicial Android de CAMERA e RECORD_AUDIO com explicação e opção de negar. Consulta real do sistema na captura, sem confiar em grant vencido. iOS mantém fluxo anterior.
- Background pausa ASR, tenta finalizar vídeo, libera câmera/cache; ao voltar, reativa apenas preview de câmera previamente escolhido na mesma instância. Após morte do processo, câmera precisa ser reativada manualmente. Não promete salvar vídeo interrompido por kill forçado.
- Testes de persistência e WAV, teste nativo de manifesto, replays anteriores mantidos. Medir impacto de checkpoints no S6 Lite.
- Laboratório ASR completo, VAD neural e reconexão remota após morte do processo reservados para versões posteriores.

- Requisições concorrentes de checkpoint são serializadas; remoção da antiga consulta de permissão via gravador extra. Teste adicional simula recuperação de diagnóstico ativo e continuação do PCM.
