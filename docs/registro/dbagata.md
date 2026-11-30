# `dbagata/` — biblioteca de relatórios Agata (issue #31)

Medido em 30/11/2026 na `base-php85` (depois da PR #72). Branch `dbagata/php85`.

## Ponto de partida

- 608 arquivos, 216 de código (`.php`, `.class`, `.inc`). 75 telas da raiz carregam o Agata
  (`dbagata/classes/core/AgataAPI.class`), mais 7 arquivos fora da raiz (`model/`, `libs/db_libsys.php`, `app/`, RPCs).
- O núcleo (#16, commits `f7763dd09`, `79e078faf`, `0d07ff17a`, `9662d73e4`, `4e2be45c9`, `a87577011`) já tinha alterado
  104 arquivos do `dbagata/`: `$s{i}`, assinaturas do jpgraph, construtores PHP 4, `each()`, `create_function`,
  `get_magic_quotes_runtime` e a soma de texto da linha 95 do `AgataQuery.class`.
- `php -l`: 3 arquivos não compilam **nos dois** (`include/createwidgets.inc`, `classes/util/GtkPopDate.class`,
  `classes/util/FileBox.class`: código GTK de desktop) — pré-existentes, ficam como estão. 2 não compilavam **só no 8.5**.
- `enumera.py` com os 216 arquivos como telas de partida (`TELAS=@lista`): `ereg*` (17 em 5 arquivos), `split(` e
  `set_magic_quotes_runtime` (2) já não existem no 7.4 (removidos no 7.0): quebram igual nos dois, ficam registrados.
  Os 7 `offset {}` são interpolação dentro de string (`"\$var{$i}"`), falso positivo do detector.
- **Banco sem dados:** a base de demonstração tem 3 CGMs e 0 inscrições, férias, alunos, bens, receitas. Só o relatório
  de CGM sai com linhas sem inserir nada.

## O que foi corrigido (forma que reproduz o 7.4)

| Arquivo | Defeito no 8.5 | Correção |
|---|---|---|
| `dbagata/classes/jpgraph/jpgraph_gantt.php:3495` | assinatura de `TextPropertyBelow::GetColWidth` incompatível com a mãe (fatal ao compilar) | `$margin=0`, como no `79e078faf`; o método ignora `$margin` e só é chamado com 2 argumentos |
| `dbagata/classes/jpgraph/jpgraph_pie.php:1194` | `PiePlotC::StrokeLabel` sem o `&$img` da mãe | `&$img`; o corpo não reatribui `$img` |
| `iss2_certibaixa002.php:55`, `iss3_emissaoalvaraveiculos001.php:64`, `iss3_emissaobicveiculos001.php:63`, `fis3_fis_imprimealvara.php:64` | `pg_num_rows`/`pg_numrows` sobre `false` (consulta sem parâmetros) | guarda do `guarda_ciclo.py`, uma linha por tela |
| `model/documentoTemplate.model.php:85` | `pg_lo_export(oid, caminho, conexão)`: a ordem antiga só o 7.4 aceita | ordem nova + `try`/`catch` devolvendo `false`, como no `4e2be45c9` |
| `dbagata/classes/reports/AgataOOParser.class:330` | `count($this->rest)` com `rest` nulo (modelo OpenOffice com sub-relatório) | `($this->rest === null ? 0 : count($this->rest))` |

Os 2 do jpgraph não são carregados por nenhum relatório (o `AgataGraph.class` só inclui `jpgraph.php`, `_line` e `_bar`):
entram porque o critério da issue é `php -l` limpo. O `AgataOOParser` só apareceu com dados (abaixo).

## Prova

- `verifica_lote.py dbagata --tudo --base origin/base-php85 --telas <as 75>`: 4b, 5, 5b, 6c OK; 7 com **75/75 idênticas**
  (antes das correções, 70/75). 6 e 6b dão "incompleto: 0 classes" porque o lote não altera classe de `classes/`.
- Relatórios com dados, decisão do usuário (30/11/2026): **cobrir o motor** (os dois caminhos do Agata), não cada tela.
  - `.agt` → PDF (`generateReport`): `pro1_relcgm002.php?z01_numcgm_inicial=1&z01_numcgm_final=60&ordenacao=z01_numcgm`,
    3 CGMs, PDF de 1 página com texto idêntico (`scratchpad/agata_pdf.py`).
  - modelo OpenOffice (`parseOpenOffice`): `sau2_receitamedica001.php?iReceita=990001` com dados inseridos em
    `unidades`, `medicos`, `prontuarios`, `sau_receitamedica`, `sau_receitaprontuario` (códigos 990001; `unidades` 1 com
    as FKs nulas, porque os padrões 0 violam as FKs). Antes da correção: 7.4 gera, 8.5 dá 500 (`count(null)`). Depois:
    `.sxw` **idêntico byte a byte**, com a prescrição inserida. Dados apagados em seguida (as 5 tabelas voltaram a 0).
  - conversão `.sxw` → PDF (`DocumentConverter::docToPdf`, usada por `db_stdClass::ex_oo2pdf`): chamada direto nos dois
    containers sobre o `.sxw` da receita: 1 página, texto idêntico.
- `iss2_relatorioinscricoes002` foi tentado: sem `issbase`, sai o PDF com cabeçalho e 0 linhas, igual nos dois.

## Roteamento

As 72 telas que ainda iam ao 7.4 entraram no `faseb_map` (`rotear.py abas`); as 75 respondem com `X-Ecidade-Runtime`
do 8.5 (as 2 `soc2_` pelo `location` do `soc`, a `sys4_geradorteladinamica001` já estava no map).
Três delas dão 500 **nos dois** sem parâmetros (`cai2_receisub002`, `cad1_reliptuender002`, `fis2_fis_autoinf002`):
quebram igual, não é migração.

## Fora deste lote

- `enumera.py` seguir os `.class`/`.inc` do Agata: os `include` do `AgataAPI.class` usam `AGATA_PATH . "/..."` e o
  `include_path`, não um caminho literal; trocar a regex não basta, e o universo de todas as áreas muda (a issue pede
  combinar com o grupo).
- Cada uma das 75 telas com dados próprios: exige montar dados de várias tabelas por tela (ex.: ISS precisa de
  `issbase`, `tabativ`, `ativprinc`, `ativid`). Fica para quando houver base com dados.
