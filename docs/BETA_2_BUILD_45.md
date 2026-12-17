# FlowText 0.10.0+45

Base da versão desktop com os controles, reconexão e paleta da Oitosete.

## Abertura

Após consultar o modo salvo, o app prepara o reconhecimento em paralelo à restauração do roteiro. O mesmo motor recebe silêncio sintético no aquecimento do Nemotron e do detector Silero, sem abrir o microfone. O detector é reiniciado antes da leitura. Se o Silero falhar, permanece o detector por energia. O modo velocidade dispensa a preparação de voz.

A abertura mostra a logo da Oitosete e a barra animada sobre fundo preto, sem mensagens nem botões. A espera pela voz é limitada a 25 segundos depois da restauração. O motor pode continuar preparando após esse limite. Nenhum áudio real é gravado pelo aquecimento.

## Validação no Galaxy Tab S6 Lite 2022

1. Exporte o diagnóstico da 44 antes da atualização. A 45 usa outro diretório.
2. Abra em modo voz a partir do app encerrado. Meça o tempo até a tela principal e confirme que o microfone continua desligado. Confira a transição automática para o editor.
3. Faça leituras do mesmo roteiro falando imediatamente e após 5 segundos. Compare a primeira palavra audível com o primeiro destaque, a fila e os descartes no primeiro minuto.
4. Confira no evento asr_resume os campos startup_ms, warmup_ms, vad_warm_ms e vad_prepared. A carga total inclui os aquecimentos.
5. Teste pausa, retorno, velocidade, segundo plano e reconexão do desktop. O painel deve acompanhar o estado da voz.
6. Exporte flowtext_build45_log.json e flowtext_build45_audio.wav.

A prontidão indica inicialização concluída. Não garante transcrição em tempo real. Resultados no tablet ainda pendentes.
