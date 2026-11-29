# Login direto no PHP 8.5 (sem proxy)

Frente *Ambiente e linha de base*. Pendência herdada da Fase 0 (`nucleo/ambiente-base-php74`): "o login direto pelo
PHP 8.5 retorna HTTP 500 ao carregar o CAPTCHA legado". Medido em 24/11/2026 na `base-php85` `b4abedcf8` e **refeito em
29/11/2026 na `base-php85` `1a9270329`**, que já tem a troca do `lcobucci/jwt` no composer do 8.5 (PHP8-60, PR #58).

## Resultado

- **CAPTCHA:** resolvido (`fd76939af`).
- **Token (o 500):** vem do `vendor/` do 7.4 (`lcobucci/jwt` 3.4.0), que o 8.5 do laboratório monta junto com
  `ecidade/`. Com o `vendor/` do 8.5 da PHP8-60 (Laravel 8 + `lcobucci/jwt` 4.1.5), **o login direto no 8.5 passa
  igual ao 7.4** em todos os passos. Uma diferença no conteúdo do token: as datas (abaixo).
- **Ainda não fecha na configuração padrão:** nenhum contêiner web do 8.5 (laboratório `e74` nem raiz) monta o
  `runtime-85/vendor`. E a trava atual do 8.5 (Laravel 13, PHP8-62) para o login no Passport 13 (PHP8-39), não no jwt.

| Passo | 7.4 (`:8074`) | 8.5, `vendor/` do 7.4 (padrão do lab) | 8.5, trava da PHP8-60 (Laravel 8, jwt 4.1.5) | 8.5, trava atual (Laravel 13, jwt 5.7.0) |
| --- | --- | --- | --- | --- |
| `GET /login.php` | 200 | 200 | 200 | 200 |
| `GET /carregaCaptcha.php` | PNG 215×80 | PNG 215×80 | PNG 215×80 | PNG 215×80 |
| `POST /v4/login` (`dbseller`) | 200, `Bearer`, `expires_in` 86400 | **500**, `It was not possible to parse your key, reason: ` | **200**, `Bearer`, `expires_in` 86400 | **500**, `The authorization grant type is not supported by the authorization server.` |
| token: cabeçalho, claims, assinatura | `RS256`; `aud exp iat jti nbf scopes sub`; 512 bytes | — | iguais ao 7.4 | — |
| `GET /extension/desktop` | 200 | 302 para `login.php` | 200 | 302 para `login.php` |
| `buscar-favoritos` com o Bearer | 200, `data: []` | não chega | 200, `data: []` | não chega |
| Bearer inválido (`abc.def.ghi`) | 500, `Unauthenticated.` | 500, idem | 500, idem | 500, idem |
| `PUT /v4/logout` | 200 | não chega | 200 | não chega |
| o Bearer depois do logout | 500, `Unauthenticated.` | — | 500, `Unauthenticated.` | — |
| `GET /extension/desktop` depois | 302 para `login.php` | — | 302 para `login.php` | — |

O 500 com `Unauthenticated.` para Bearer inválido é do PR (o `Handler` não devolve 401), igual no 7.4.

### As datas do token com o jwt 4.1.5

`exp`, `iat` e `nbf` saem **inteiros** no 7.4 e **com fração de segundo** no 8.5. Exemplo: `exp` 1796067190 no 7.4 e
1796067479.869479 no 8.5. O token fica 28 bytes maior (988 contra 960). O `lcobucci/jwt` 4 grava as datas com
microssegundos por padrão, e o `league/oauth2-server` 8.3.2 chama o `builder()` sem pedir inteiros
(`AccessTokenTrait.php:62`).

- A RFC 7519 aceita `NumericDate` fracionário.
- No 8.5, o próprio servidor aceita o token: favoritos 200 e logout 200.
- Nenhum PHP nem JavaScript de `ecidade/` (fora o `vendor/`) decodifica o token. O front usa o `expires_in` da resposta.
- Cliente externo que decodifique o JWT e espere inteiro pode estranhar.

A prova da PHP8-60 (`docs/migracao-laravel/jwt-php85.md`) registrou as datas só como "numéricos". A decisão fica com a
frente Laravel. O `league/oauth2-server` 9.4.1 da trava atual chama o `builder()` do mesmo jeito
(`AccessTokenTrait.php:67`): a diferença deve continuar, mas não foi medida, porque o login para antes.

### A trava atual (Laravel 13)

Com o `runtime-85/vendor` da trava de hoje, o app sobe: `login.php` 200, e o `POST /v4/login` chega ao `AuthService`.
Para em `AuthorizationServer.php:189` (`unsupportedGrantType`), chamado de `AuthService.php:393`. É o **ponto 2** do
rascunho da PHP8-39 (`docs/migracao-laravel/passport13-rascunho.md`): o Passport 13 só aceita `grant_type=password` com
`Passport::enablePasswordGrant()`. O patch proposto lá (`anexos/passport13/patches/0001-auth-service-provider.patch`)
ainda não foi aplicado. Isso confirma pela rota HTTP, com banco, o que o rascunho mediu sem banco.

## O que falta, e de quem

1. **Frente Laravel (PHP8-39):** aplicar os patches do Passport 13 (pontos 2 e 9 do rascunho). Sem eles, o login no 8.5
   com a trava atual não passa do grant.
2. **Frente Ambiente (esta):** fazer o contêiner web do 8.5 montar o `runtime-85/vendor`, como o `override` abaixo faz.
   Hoje só existe fora do git. Montar a trava atual antes do item 1 troca o 500 do jwt pelo 500 do grant, e muda o
   `vendor/` de todas as telas do 8.5 que a suíte de regressão compara. Por isso não foi feito neste PR.
3. **Frente Laravel (PHP8-60):** decidir se as datas fracionárias do token importam.

## Causa do 500 com o `vendor/` do 7.4

Pilha (`storage/logs/laravel.log`):

```text
Lcobucci\JWT\Signer\InvalidKeyProvided::cannotBeParsed()
  vendor/lcobucci/jwt/src/Signer/OpenSSL.php(85)  validateKey()
  vendor/lcobucci/jwt/src/Signer/OpenSSL.php(42)  getPrivateKey()
  vendor/lcobucci/jwt/src/Builder.php(548)        createSignature()
  vendor/league/oauth2-server/src/Entities/Traits/AccessTokenTrait.php(70)  convertToJWT()
```

`OpenSSL::validateKey()` testa `is_resource($key)` (linha 84). Desde o PHP 8.0, `openssl_pkey_get_private()` devolve um
objeto `OpenSSLAsymmetricKey`, não um recurso. A chave é válida, mas a checagem da biblioteca não reconhece o tipo novo:

| Runtime | `openssl_pkey_get_private(storage/oauth-private.key)` | `is_resource()` |
| --- | --- | --- |
| 7.4.33 | `resource` | `true` |
| 8.5.13 | `OpenSSLAsymmetricKey` | `false` |

O `reason:` vem vazio porque `openssl_error_string()` não tem erro a relatar. A chamada é interna
(`AuthService::requestToPassport` → `AuthorizationServer::respondToAccessTokenRequest`), então o
`POST /v4/oauth/token` cai no mesmo ponto, como já medido em `regressao/baseline/lab-lar12-resultado.md`.

## CAPTCHA

`securimage/securimage.php` e `securimage/WavFile.php` não compilavam no 8.x (acesso a string com chaves, `$s{i}`).
Corrigido em `fd76939af` (`$s{i}` → `$s[i]`, 2 linhas), já na `base-php85`. `carregaCaptcha.php` passou de HTTP 500 a
PNG no 8.5, com as mesmas dimensões do 7.4.

Não exercitado: a conferência do código digitado (`Securimage::check`). O `AuthService::validaCaptcha` só a chama com
`UTILIZA_CAPTCHA=true` ou a partir da 3ª tentativa errada.

## Ambiente

Laboratório `e74` (`regressao/lab/docker-compose.e74.yml`), banco restaurado do `regressao/baseline/baseline.dump` v2
(sha256 `97251574…0fad`), `.env` do exemplo (`UTILIZA_CAPTCHA=false`), chaves locais do Passport geradas por
`passport:keys` (RSA 4096: assinatura de 512 bytes). O proxy (`:8190`) manda tudo ao 7.4. Por isso o 8.5 foi medido
direto na porta dele.

Os dois `vendor/` do 8.5 foram instalados com a imagem pinada do Composer do 8.5 (`docker/composer-85/`):

| Coluna | Trava | Pacotes do login |
| --- | --- | --- |
| trava da PHP8-60 | `ecidade/composer-85.json`/`.lock` e `ecidade/patches/` em `a4f604512` (PHP8-87, a última antes do Laravel 13) | Laravel 8.73.2, Passport 10.4.2, `league/oauth2-server` 8.3.2, `lcobucci/jwt` 4.1.5 |
| trava atual | `ecidade/composer-85.lock` de hoje (`6b0bab334`, PHP8-62) | Laravel 13.43.0, Passport 13.12.0, `league/oauth2-server` 9.4.1, `lcobucci/jwt` 5.7.0 |

## Como repetir

Com o laboratório `e74` no ar (`regressao/README.md`, seção 1). O fluxo do navegador está em
`docs/registro/login-direto-php85-fluxo.sh`:

```bash
bash docs/registro/login-direto-php85-fluxo.sh http://localhost:8074 /tmp/login-74
```

```bash
bash docs/registro/login-direto-php85-fluxo.sh http://localhost:8185 /tmp/login-85
```

Para o 8.5 com um `vendor/` do 8.5, instale a trava e recrie só o contêiner do 8.5 com um `override` (fora do git) que
monte o `vendor/` e um `bootstrap/cache` próprio. O de `ecidade/` tem `packages.php` e `services.php` gerados do vendor
do 7.4.

```yaml
# .local/e74-vendor85.override.yml (caminhos relativos a regressao/lab)
services:
  ecidade74_php85:
    volumes:
      - ${VENDOR85:?defina VENDOR85}:/var/www/html/vendor:ro
      - ${CACHE85:?defina CACHE85}:/var/www/html/bootstrap/cache
```

```bash
bash docker/composer-85/composer-85.sh install --no-scripts --ignore-platform-req=php+
```

```bash
mkdir -p runtime-85/bootstrap-cache-l13 && chmod 777 runtime-85/bootstrap-cache-l13
```

```bash
cd regressao/lab && VENDOR85=../../runtime-85/vendor CACHE85=../../runtime-85/bootstrap-cache-l13 docker compose -f docker-compose.e74.yml -f ../../.local/e74-vendor85.override.yml up -d --no-deps ecidade74_php85
```

Para a trava da PHP8-60, extraia `composer-85.json`, `composer-85.lock` e `patches/` de `a4f604512` para
`runtime-85/l8/`. Rode o mesmo `docker run` do `composer-85.sh`, com `runtime-85/vendor-l8` em `/app/vendor` e os três
montados sobre os de `/app`. Depois use `VENDOR85=../../runtime-85/vendor-l8`.

Para voltar ao padrão, recrie o contêiner sem o `override`:

```bash
cd regressao/lab && docker compose -f docker-compose.e74.yml up -d --no-deps ecidade74_php85
```

## Notas para Mac com Apple Silicon (colima, aarch64)

- `docker/php74-apache/Dockerfile` não constrói: o repositório do PostgreSQL é declarado com `arch=amd64` e o
  `apt update` falha. Funciona usar uma imagem `ecidade-php74` amd64 já construída, rodando emulada
  (`platform: linux/amd64`).
- Emulado, o Apache não cria o mutex padrão (`AH00023: Couldn't create the mpm-accept mutex`). Resolve com um arquivo
  local contendo `Mutex posixsem`, montado em `/etc/apache2/conf-enabled/zz-mutex.conf`, por um `override` do compose
  fora do git. Nos comandos acima, ele entra como mais um `-f` antes do `override` do vendor.
- No bind mount do colima, `chgrp www-data` não tem efeito, mas o `www-data` lê a chave do Passport e grava em
  `storage/`, `tmp/` e `bootstrap/cache/` (conferido nos dois runtimes).
- A imagem do Composer do 8.5 constrói em aarch64. Cada `vendor/` instalou em poucos minutos.
