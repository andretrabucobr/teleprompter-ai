# Oitosete FlowText — v0.10.0 (Beta 2 — Smart Seek e Remote Studio)

## Build 36 — VAD adaptativo e alinhamento estável

- Calibração adaptativa do ruído ambiente, início rápido para voz clara e histerese com pausa de 300 ms.
- Primeira âncora por palavra longa única somente nos três primeiros termos do roteiro; saltos posteriores exigem contexto, com busca de até 40 palavras.
- Cursor automático monotônico: revisões parciais não fazem a leitura voltar; busca manual continua redefinindo a âncora.
- Primeira hipótese, primeiro match e primeiro destaque passam a ter tempos e eventos separados no diagnóstico.
- Mantém Nemotron `streaming_320`; modelo, tamanho do chunk e fluxo de gravação não foram trocados.

Consulte `docs/BETA_2_BUILD_36.md` para critérios e limitações da validação.

Projeto **completo** para Android e iOS. Este pacote incorpora a v0.9.2 consolidada, o ícone com 25% mais margem da atualização posterior e uma compilação Android otimizada.

## Novidades da Beta 2

- Fonte de 12 a 200 pontos lógicos, com persistência local.
- Smart Seek: repetir parágrafo, navegar com arraste, pressionar uma palavra e desfazer posicionamento. O cursor ASR é reancorado sem parar a gravação.
- Hipóteses parciais: caminho rápido para sequência exata adjacente, frames de 50 ms no streaming e destaque sem alterar o peso tipográfico. Retorno automático experimental limitado a nova fala streaming com contexto único.
- Remote Studio: abra o endereço HTTP exibido no pareamento no navegador; use o PIN. Monitor de texto sincronizado, seleção por palavra, rolagem, atalhos, ajustes e reconexão.
- Reposição de conexão nativa após desbloquear, reconexão com backoff e identificação por cliente. Apenas um operador por sessão.

Veja `docs/BETA_2_V0100.md` para critérios de teste e limitações.

## Funcionalidades preservadas

- Reconhecimento de fala por streaming em português, com Whisper como alternativa nos perfis que o incluem.
- Modo Voz disponível na entrada; tela cheia ao iniciar; tela permanece acesa durante a leitura.
- Destaque exclusivo da última palavra reconhecida na cor `#D1D93F`.
- Avanço por reconhecimento e pausa vinculada à fala conforme a lógica atual da v0.9.1; os dispositivos ainda precisam de validação.
- Gravação de vídeo e áudio compartilhado, modo espelho e controle remoto pela LAN.
- Splash preto com a logo e nome instalado **Oitosete FlowText**.
- Ícone preto com símbolo menor e maior margem no Android e iOS.

## Perfis do reconhecimento

| Perfil | Modelo no instalador | Vantagem | Limitação |
|---|---|---|---|
| `streaming` | Nemotron + Whisper Tiny | Preserva fallback da versão anterior | Arquivo grande |
| `streaming_leve` | Nemotron somente | Remove o tamanho do Whisper Tiny | Não há Whisper caso o streaming falhe |
| `base` | Whisper Base | Instalador consideravelmente menor que com Nemotron | Reconhecimento em janelas, não é streaming |
| `tiny` | Whisper Tiny | Menor modelo Whisper | Precisão inferior em algumas palavras |
| `small` | Whisper Small | Potencialmente mais precisão | Maior uso de CPU/RAM e arquivo maior |

**Não foi substituído nem comprimido novamente o Nemotron:** isso poderia prejudicar a precisão. A maior redução possível do instalador exige um modelo menor ou download do modelo sob demanda, o que requer uma nova implementação e testes.

## Compilação Android

A compilação online padrão agora usa `release_arm64`: APK de produção em modo release para celulares Android de 64 bits (ARM64), sem as ferramentas de depuração embutidas no APK debug. A opção `release_todas` gera APK separado por ABI; `debug` permanece disponível para diagnóstico.

O GitHub Actions cria `relatorio_tamanho_build.md` com tamanho do APK e categorias de componentes, e publica os valores no resumo da execução. O APK de release gerado pelo CI destina-se a **testes**; não confundir com assinatura de publicação na Play Store.

**Instalação sobre APK debug:** a assinatura pode não coincidir. Faça backup dos roteiros antes de desinstalar a versão anterior, pois dados locais podem ser apagados.

## Como atualizar o GitHub

Leia `COMO_ATUALIZAR_GITHUB.md`. Não misture arquivos de versões anteriores. O workflow está em `.github/workflows/build-mobile.yml`; cópia em `WORKFLOW_GITHUB_COPIAR.txt` caso o GitHub não aceite a pasta oculta.

## Estado da validação

A validação desta versão requer `flutter analyze`, `flutter test` e teste em dispositivos. **Flutter, Android SDK e Xcode não estavam disponíveis no ambiente de edição**; não houve compilação nem teste de hardware da v0.10.0. Os tamanhos finais devem ser obtidos no relatório do GitHub Actions.

## Build 37 — rolagem suave por voz

Veja [notas e limites](docs/BETA_2_BUILD_37.md). Nemotron 320 ms; destaque imediato, interpolação visual até a linha reconhecida, VAD adaptativo revisado e exportações 37.

## Build 38 — continuidade e refinamento da rolagem

Veja [notas](docs/BETA_2_BUILD_38.md). Nemotron 320 ms preservado.

## Build 39 — consistência do cursor

Veja [notas](docs/BETA_2_BUILD_39.md). Rolagem da Build 38 preservada; novos testes de alinhamento e VAD.

## Build 40 — experimento de reconhecimento acústico

Veja [notas](docs/BETA_2_BUILD_40.md). Build 39 preservada; rolagem e alinhador sem alterações.

## Build 41 — continuidade do alinhamento

Veja [notas](docs/BETA_2_BUILD_41.md). Decodificador da Build 40 mantido, replays de trechos reais 38–40 e pré-verificação opcional de permissão Android.

## Build 42 — estabilidade e recuperação de sessão

Veja [notas](docs/BETA_2_BUILD_42.md). Android singleTask, checkpoints privados de sessão e diagnóstico e permissões iniciais.

## Build 43 — laboratório ASR

Veja [notas](docs/BETA_2_BUILD_43.md). Cooldown de pré-carga após pressão de memória; VAD neural em observação no diagnóstico; laboratório local de traces e replay.

## Build 44 — VAD híbrido e contexto local

Veja [notas](docs/BETA_2_BUILD_44.md). Silero no controle de leitura com fallback, formas contextuais e laboratório com referência humana opcional.
