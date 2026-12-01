# `cai3_gerfinanc013.php:339` e `:574` alcançados por requisição, com a correção da #62 (2026-12-01)

Evidência de execução pedida na revisão do PR #92 (issue #62, comparações frouxas), a partir do rastreio de 30/11
(`rastro-gerfinanc013-linha574-2026-11-30.md`). Código testado: o da branch `financeiro/issue62-comparacoes-frouxas`
(commit `c15f023ea`), nos dois runtimes (7.4 em `:8080`, 8.5 em `:8085`), sem alterar nenhum arquivo versionado.

## Requisição

`GET /cai3_gerfinanc013.php?numcgm=1&db_datausu=2026-11-30&tipos=3&tipostodos=3&dtini=--&dtfim=--&exercini=&exercfim=&parReceit=&desconto=0`
(a mesma do rastreio), sessão `dbseller` restaurada antes de cada requisição, com `DB_itemmenu_acessado=10044` e
`DB_modulo=1` (sem a primeira, o rodapé do `fpdf151/pdf.php:186` falha e a resposta não é PDF).

Banco: cópia isolada `ecidade_carne` do `ecidade` (nomes trocados só durante a medição e devolvidos; ver o fim).

- Dados: o débito do rastreio (numpre **9000001**, 2 parcelas, R$ 100,00 cada, tipo 3) **mais o numpre 9000002** (2 parcelas, R$ 50,00,
  tipo 3, mesmo CGM). O segundo numpre é o que faz o laço trocar de numpre e chegar à linha 339.
- Cenário **SEM exercício**: tabela `divida.divida` sem linhas desses numpres (`$exercicios` fica `""`).
- Cenário **COM exercício**: `divida.divida` com 9000001 → 2025; 9000002 → 2024 e 2025 (`$exercicios` = `25` e `24,25`).

## Prova de alcance

`log_statement='all'` só no banco `ecidade_carne` (com `RESET` no fim), SQL dos dois runtimes normalizado (carimbos de data/hora e o PID do
`application_name`):

| Cenário | SQL 7.4 × 8.5 | Consultas `select distinct v01_exerc from divida where v01_numpre = N` |
|---|---|---|
| SEM | 36 linhas, **idêntico** | 9000001 ×3, 9000002 ×2 |
| COM | 36 linhas, **idêntico** | 9000001 ×3, 9000002 ×2 |

O SQL **não distingue o ramo** da comparação (a consulta vem antes dela e é igual nos dois cenários); por isso a prova de alcance é a
**linha impressa no PDF**, cuja montagem avalia a comparação:

- **Linha 339** (dentro do laço, quando o numpre muda): a 3ª consulta de 9000001 é a da iteração em que a linha do resultado já é a de
  9000002; a célula `TOTAL DO NUMPRE (1) 9000001 …` só é escrita ali. Ela está no PDF.
- **Linha 574** (depois do laço): a célula `TOTAL DO NUMPRE (2) 9000002 …` está no PDF, e a 2ª consulta de 9000002 é a de antes dela.

Contraprova de que o cenário SEM distingue o ramo: a versão **anterior** à correção (`git show c15f023ea^:...`, copiada para um arquivo
temporário já removido) no 8.5 imprime `TOTAL DO NUMPRE (1) 9000001 - EXERCICIO:` e `(2) 9000002 - EXERCICIO:` (texto sobrando); no 7.4,
`(1) 9000001` e `(2) 9000002` sem o sufixo. Com a correção, o 8.5 passa a imprimir como o 7.4.

## Texto do PDF (pypdf, data e hora normalizadas)

| Cenário | Páginas 7.4 / 8.5 | Texto 7.4 × 8.5 | Linhas de total |
|---|---|---|---|
| SEM exercício | 1 / 1 | **igual** (md5 `737dad35…`) | `(1) 9000001` e `(2) 9000002`, sem `EXERCICIO` |
| COM exercício | 1 / 1 | **igual** (md5 `e8374c83…`) | `(1) 9000001 - EXERCICIO: 25` e `(2) 9000002 - EXERCICIO: 24,25` |
| SEM, versão anterior à correção (contraprova) | 1 / 1 | **diferente** | só o 8.5 acrescenta ` - EXERCICIO: ` |

Nenhuma diferença entre 7.4 e 8.5 com a correção aplicada.

## O que ficou de fora (pendente)

- Cada ponto tem duas ocorrências de `strlen($exercicios)` no mesmo ternário: a do ramo `$temparcel == true` (` - PARCELAMENTO: … (exercícios)`)
  e a do ramo `else`. Os dados usados não têm parcelamento (`termo` sem linha para o numpre), então **só a ocorrência do `else` foi
  alcançada**, em 339 e em 574. Falta uma linha em `divida.termo` com `v07_numpre` = 9000001 (e `v07_instit = 1`) para alcançar a outra.
- `cai3_gerfinanc003` e `cad4_geracarneiptutxt_eldorado`: bloqueados pelas issues #98 e #99 (ver abaixo). `cai2_emitenotif002:3344` e
  `cai4_geraextrato:303` não foram exercitados nesta execução.

## Tabela final dos 10 pontos da #62

| Ponto da #62 | Alcançado em execução? | Evidência |
|---|---|---|
| `cai3_gerfinanc013:339`, ocorrência do ramo `else` | **sim** | célula `TOTAL DO NUMPRE (1) 9000001` no PDF, SEM e COM, texto 7.4 = 8.5 |
| `cai3_gerfinanc013:339`, ocorrência do ramo `$temparcel` | não (pendente) | falta linha em `divida.termo` para o numpre |
| `cai3_gerfinanc013:574`, ocorrência do ramo `else` | **sim** | célula `TOTAL DO NUMPRE (2) 9000002` no PDF, SEM e COM, texto 7.4 = 8.5 |
| `cai3_gerfinanc013:574`, ocorrência do ramo `$temparcel` | não (pendente) | idem |
| `cad4_geracarneiptutxt_eldorado:1263` (`$k00_valor`) | pendente: bloqueado pela issue #99 | 500 no 8.5 na linha 167 |
| `cad4_geracarneiptutxt_eldorado:1263` (`$k00_numpar`) | pendente: bloqueado pela issue #99 | sem alteração no código (nunca é 0) |
| `cai3_gerfinanc003:1909` | pendente: bloqueado pela issue #98 | 500 no 8.5 em `regraEmissao.model.php:88` |
| `cai3_gerfinanc003:1913` | pendente: bloqueado pela issue #98 | idem |
| `cai2_emitenotif002:3344` | não exercitado | fora desta execução |
| `cai4_geraextrato:303` | não exercitado | fora desta execução |

Issues: https://github.com/Segunddo/e-cidade/issues/98 e https://github.com/Segunddo/e-cidade/issues/99 (a #99 foi reproduzida: sem
`anousu` o SQL fica `where j18_anousu = union …`, `db_query` devolve `false` e o `pg_numrows(false)` vira `TypeError` no 8.5; com `?anousu=2026`
as duas versões respondem 200 com a página inicial, sem chegar à linha 1263).

## Como recriar o banco `ecidade_carne`

Aplicado só nessa cópia; o `ecidade` original ficou intacto (`caixa.arrecad` vazia). A cópia continua existindo até o PR #92 ser aceito.

1. `CREATE DATABASE ecidade_carne TEMPLATE ecidade;` e copiar o `search_path` do `ecidade`
   (`ALTER DATABASE ecidade_carne SET search_path = …`; o `CREATE DATABASE … TEMPLATE` não o copia, e sem ele aparece `relação "db_versao" não existe`).
2. `regressao/php/semente_carne.sql` (da branch `regressao-php74`): coluna `numpref.k03_encargoscarneunica`, `numpref` 2024–2027, débito 9000001 e recibo 9100001.
3. Segundo numpre:
   ```sql
   set session_replication_role = replica;
   insert into caixa.arrecad (k00_numpre,k00_numpar,k00_numcgm,k00_dtoper,k00_receit,k00_hist,k00_valor,k00_dtvenc,k00_numtot,k00_numdig,k00_tipo)
   select 9000002,p,1,date '2026-02-10',1,1,50.00,date '2026-12-31'+(p*30),2,0,3 from generate_series(1,2) p;
   insert into caixa.arrenumcgm values (1,9000002);
   insert into caixa.arreinstit values (9000002,1);
   ```
4. DDL 1 de 3 autorizados: `caixa.arrelanc`, da migration `ecidade/database/migrations/2024_04_29_083613_criar_tabela_arrelanc.php`
   (`CREATE TABLE IF NOT EXISTS caixa.arrelanc (k00_numpre integer NOT NULL, k00_codlanc integer NOT NULL, PRIMARY KEY (k00_codlanc, k00_numpre))`).
   Sem ela, `libs/db_sql.php` responde "VERIFIQUE INFLATORES!!!" (a consulta usa `arrelanc`). Nenhum outro DDL foi necessário.
5. Cenário COM (e só ele), na mesma sessão com `set session_replication_role = replica`:
   `insert into divida.divida (v01_coddiv,v01_numcgm,v01_instit,v01_numpre,v01_exerc) values (9000001,1,1,9000001,2025),(9000002,1,1,9000002,2024),(9000003,1,1,9000002,2025);`
   (no fim desta execução as 3 linhas foram removidas).

Troca de nomes: com os contêineres PHP parados, `ecidade` → `ecidade_bateria` e `ecidade_carne` → `ecidade`; a volta é o inverso. Conferência
final: `\l` mostra `ecidade` e `ecidade_carne`, e `select count(*) from caixa.arrecad` dá 0 no `ecidade` e 4 no `ecidade_carne`.
