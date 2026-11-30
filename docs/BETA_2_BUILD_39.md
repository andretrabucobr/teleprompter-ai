# Build 39 — consistência do cursor

- Compara a âncora de prefixo com o caminho guloso quando este para cedo. Caso real: o 'eu' da lista de palavras curtas confundiu o alinhador com as duas frases 'Eu quero...'.
- Final idêntica à parcial pode confirmar o caminho de correspondências anterior mesmo se o VAD restringir a busca a adjacências. Não confirma posição apenas por ter sido pintada. Busca manual limpa o caminho.
- Cauda única de três palavras exatas recupera omissão/substituição inicial; não aceita múltiplas ocorrências.
- VAD usa percentil alto em janelas de ruído moderado e estável, para melhorar o silêncio oscilante. Ainda exige teste físico.
- Cache: registra motivo de liberação, permite nova preparação após liberação serializada; preserva liberação por pressão de memória. Reaquecimento dispensado se suspenso há menos de 15 s. Não garante permanência do modelo em RAM.
- Rolagem suave, Nemotron 320 ms e regras de frases repetidas da Build 38 mantidos. Novos testes de regressão. Executar Flutter analyze/test e APK antes de validar no tablet.
