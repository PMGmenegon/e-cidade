# Divergências conhecidas (7.4 × 8.5)

Telas que respondem diferente no 7.4 e no 8.5 por um motivo já caracterizado, e que ficam assim por decisão do
usuário. O `scratchpad/verifica_lote.py` (passo 7) lê a primeira coluna desta tabela e não conta essas telas como
regressão; a suíte usa a mesma lista em `regressao/conhecidas.tsv`. Linha marcada "Corrigida" volta a contar.

| Tela | Motivo | Prova | Decisão |
|---|---|---|---|
| `func_codigo.php` | `highlight_string()` (linhas 85 e 89) mudou o HTML no PHP 8.3: `<pre><code>` com `\n` em vez de `<code><span>` com `<br />`. O código exibido é o mesmo; muda só a marcação. Reproduzir o 7.4 exigiria reescrever a saída da função. | `docker exec ecidade_php74 php -r 'echo highlight_string("<?php 1;", true);'` × o mesmo no `ecidade_php85` | usuário, 30/11/2026 (#17) |
