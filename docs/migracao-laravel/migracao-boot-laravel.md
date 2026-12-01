# Prova isolada do boot do Laravel 13

## Resultado em 26/11/2026

O perfil isolado iniciou a aplicação com PHP 8.5.12 e Laravel 13.43.0, carregou os providers
declarados em `configuration/app.php`, inicializou o kernel HTTP e o kernel de console e registrou
**1.422 rotas**. No kernel HTTP, as **28 classes de middleware configuradas** também puderam ser
carregadas. A rota OAuth preservou o caminho `v4/oauth/token`.

Foram encontrados e corrigidos três problemas de compatibilidade no código da aplicação:

1. **Passport 13 removeu `Passport::routes()`.** `AuthServiceProvider` agora usa essa chamada
   quando ela existe (Passport 10) e, nas versões novas, configura o prefixo para o provider do
   Passport registrar as rotas. A prova confirma que a rota de token continua em
   `v4/oauth/token`.
2. **Passport 13 renomeou `CheckClientCredentials` para `CheckToken`.** O kernel HTTP mantém a
   classe antiga quando disponível; quando não está, atualiza o alias `clientCredential` para
   `CheckToken` e sincroniza o mapa de middlewares com o Router. Assim, o código também preserva
   a compatibilidade com Passport 10.
3. **PHP 8.5 depreca o cast `(integer)`.** As duas ocorrências do middleware de permissões foram
   trocadas por `(int)`, que mantém o mesmo resultado.

O bootstrap do console funciona, mas a enumeração de todos os comandos Artisan continua bloqueada
por uma dependência legada descrita em *Limites e falhas ainda abertas*. Portanto, o resultado
não certifica a execução da aplicação, das requisições HTTP nem dos comandos.

## Como reproduzir

```bash
bash ecidade/tests/sistema/boot/roda-boot-85.sh
```

O perfil em `ecidade/tests/sistema/boot/` fixa Laravel `13.43.0` e usa no lock Passport `13.12.0`,
Tinker `3.2.0` e Intervention Image `2.7.2`. O runner instala o vendor em um diretório temporário
e o remove ao terminar; não altera `ecidade/vendor/` nem o vendor já versionado em `runtime-85/`.
O Composer do sistema exibe avisos próprios de depreciação durante a instalação; os dois processos
PHP do teste terminam sem avisos ou depreciações.

O teste usa o `configuration/` real e a lista real de providers. Sobrescreve apenas configurações
de teste: chave e ambiente, banco SQLite em memória e caminho do Passport. Não conecta ao banco
compartilhado, não chama serviços externos e não executa comandos.

## O que foi testado

- O `bootstrap/app.php` real, o caminho customizado `ecidade/configuration/` e os vínculos dos
  kernels HTTP e de console.
- O boot de todos os providers configurados, incluindo Passport, Tinker, Intervention Image e os
  providers da aplicação.
- O carregamento das rotas reais, a rota OAuth e a existência/carregabilidade das classes usadas
  pelos middlewares HTTP.
- O bootstrap do kernel de console. O runner não materializa todos os comandos, pois isso alcança
  classes legadas; há uma opção de diagnóstico descrita abaixo.

Para evitar efeito colateral, `test_boot.php` usa um `modification()` de teste que retorna o caminho
original dos arquivos e registra o autoloader legado de `libs/db_autoload.php`. Esse arranjo não
carrega o `bootstrap.php` completo nem as modificações do cliente.

## Falhas encontradas e resolução

| Falha observada | Classificação | Resolução |
|---|---|---|
| `Laravel\Tinker\TinkerServiceProvider` ausente no primeiro perfil | O teste não instalava uma dependência listada pela aplicação; não era falha do código de boot | Acrescentados Tinker, Passport e Intervention Image ao perfil isolado, com versões resolvidas para Laravel 13 |
| `Call to undefined method Laravel\Passport\Passport::routes()` | Incompatibilidade real do provider da aplicação com Passport 13 | Compatibilidade condicional em `AuthServiceProvider`; teste verifica a rota OAuth |
| Classe `CheckClientCredentials` inexistente | Incompatibilidade real do alias do middleware com Passport 13 | Fallback para `CheckToken` no kernel; as 28 classes de middleware carregam |
| Dois avisos de cast `(integer)` | Depreciações PHP 8.5 no middleware de permissões | Alterados para `(int)`; o teste HTTP termina sem avisos |
| Avisos `mkdir(): File exists` na segunda inicialização do runner | Defeito do próprio harness ao reutilizar a pasta temporária entre os dois kernels | O teste agora só cria as pastas se ainda não existirem |

## Limites e falhas ainda abertas

### Materialização dos comandos Artisan

Ao pedir que o kernel resolva todos os comandos, o teste chega a uma classe DAO legada e falha com:

```text
ErrorException: Undefined global variable $HTTP_SERVER_VARS
ecidade/classes/db_procarquiv_classe.php:67
```

Reprodução diagnóstica:

```bash
BOOT_TEST_ENUMERATE_COMMANDS=1 bash ecidade/tests/sistema/boot/roda-boot-85.sh
```

Isso não ocorre durante o boot do kernel: aparece ao materializar comandos que constroem serviços
legados. O projeto já registra que `$HTTP_*_VARS` não está disponível nem no PHP 5.6 de referência
e que popular esses valores mudaria o comportamento; por isso não foi corrigido nesta tarefa.
Ver [catalogo-e-metodo.md](../registro/catalogo-e-metodo.md), seção *Decisões de porte tomadas*.
Esse bloqueio precisa ser avaliado junto à compatibilidade do legado, antes de certificar o uso
completo do Artisan.

### Requisições HTTP

Nenhuma rota foi executada. O middleware global `DatabaseMiddleware` inicia transações e abre a
conexão real do e-cidade; executá-lo sem um banco de teste configurado sairia do escopo seguro
desta prova. Assim, o teste confirma boot, roteamento e carregamento das classes, não autenticação,
sessão, acesso a dados ou respostas de endpoints.

Também não foi exercitado o `bootstrap.php` completo de produção: ele carrega o vendor compartilhado
e inicializadores do legado. A prova chama o `bootstrap/app.php` real com Laravel 13 isolado para
não misturar dependências Laravel 8 e 13.

## Próximos testes necessários

1. Resolver o boot real do legado sem mascarar a semântica de `$HTTP_*_VARS`; repetir a enumeração
   dos comandos sem executar tarefas que dependem de serviços externos.
2. Montar um banco descartável para executar uma rota HTTP simples através do kernel e dos
   middlewares reais; comparar também o fluxo de autenticação/Passport.
3. Exercitar os comandos Artisan individualmente, sem iniciar jobs nem chamadas externas.
4. Só então decidir sobre a troca do bootstrap e do vendor usados em produção.

O Composer principal e o `bootstrap.php` de produção não foram alterados. As mudanças de código
ficaram nos dois providers/middlewares de Passport e no cast do middleware de permissões. Nenhum
commit foi criado.
