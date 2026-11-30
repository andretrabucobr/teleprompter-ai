# Build 41 — continuidade da hipótese cumulativa

- Base experimental Build 40: Nemotron 320 ms, blankPenalty 0,5 e endpoint guard mantidos.
- A Build 40 perdeu caminhos válidos quando a parcial cresceu durante silêncio: o modo adjacente recomeçava do último cursor final e apagava a evidência contextual anterior.
- Retém apenas correspondências cujo prefixo continua presente na hipótese atual; usa tempos dos tokens atuais e tenta extensão a partir da última correspondência, respeitando adjacência durante silêncio. Não confirma pelo cursor visual. Se o ASR retirar evidência, ainda pode haver divergência temporária ou final, por segurança.
- Sete testes: cinco casos com tokens reais extraídos dos logs 38–40 (incluindo última palavra), dois casos de segurança para revisão e busca manual. Timestamps sintéticos, não são testes de latência nem replay integral dos áudios/logs.
- Android: consulta opcional da permissão já concedida com hasPermission(request: false), sem solicitar acesso nem capturar áudio. Reutilização por até 15 s em primeiro plano; invalidação em mudança de ciclo de vida e falha de captura. startStream continua sujeito à permissão do Android. Mede preflight_reused. Não altera permissões nem ignora negativa.
- Rolagem, cores, VAD, renderização, câmera e controle remoto preservados. Sem alteração no modelo, ganho ou PCM.
- Flutter analyze/test e APK precisam ser executados; validar tempo Play→microfone e confirmar últimos índices em dispositivo.
