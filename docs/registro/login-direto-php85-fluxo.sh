#!/usr/bin/env bash
# Fluxo do login direto contra um runtime do e-cidade, igual ao que o navegador faz (templates/template_login_e-cidade.php):
#   login.php, carregaCaptcha.php, POST /v4/login, extension/desktop, buscar-favoritos com o Bearer emitido,
#   Bearer invalido, PUT /v4/logout, o Bearer depois do logout e extension/desktop de novo.
# Uso: bash docs/registro/login-direto-php85-fluxo.sh <url base, ex.: http://localhost:8185> <pasta de saida>
# Saida: uma linha por passo (codigo HTTP e resumo); respostas, cabecalhos e cookies ficam na pasta de saida.
# Usuario de teste dbseller/dbseller (o do baseline). Nao grava nada alem do que o proprio login grava no banco.
# Registro: docs/registro/login-direto-php85.md
set -uo pipefail
B="$1"; O="$2"; mkdir -p "$O"; J="$O/cookies"; rm -f "$J"
c() { curl -s -o "$O/$1.body" -D "$O/$1.hdr" -w '%{http_code}' -c "$J" -b "$J" "${@:2}"; }
loc() { grep -i '^location:' "$O/$1.hdr" | tr -d '\r' | sed 's/^[Ll]ocation: *//'; }
echo "login.php            $(c login "$B/login.php")"
echo "carregaCaptcha.php   $(c captcha "$B/carregaCaptcha.php?sid=x") $(file -b "$O/captcha.body" | cut -c1-40)"
code=$(c token -H 'Accept: application/json' -X POST "$B/v4/login" --form-string username=dbseller --form-string password=dbseller)
resumo=$(python3 -c '
import json,sys
try: d=json.load(open(sys.argv[1],encoding="latin-1"))
except Exception as e: print("nao-json:", open(sys.argv[1],"rb").read()[:160]); sys.exit()
d = d.get("data") if isinstance(d.get("data"), dict) else d
if "access_token" in d:
    print("token_type=%s expires_in=%s access=%d refresh=%d" % (d.get("token_type"), d.get("expires_in"), len(d.get("access_token","")), len(d.get("refresh_token",""))))
else:
    print({k: (str(v)[:160]) for k, v in d.items() if k in ("message","error","code","exception","file","line")})
' "$O/token.body")
echo "POST /v4/login       $code $resumo"
TOK=$(python3 -c 'import json,sys
try:
    d=json.load(open(sys.argv[1],encoding="latin-1")); d=d.get("data") if isinstance(d.get("data"),dict) else d; print(d.get("access_token",""))
except Exception: print("")' "$O/token.body")
if [ -n "$TOK" ]; then
  python3 - "$TOK" > "$O/jwt.txt" <<'PY'
import sys, json, base64
h, p, s = sys.argv[1].split(".")
dec = lambda x: json.loads(base64.urlsafe_b64decode(x + "=" * (-len(x) % 4)))
print("header", json.dumps(dec(h), sort_keys=True))
c = dec(p)
print("claims", sorted(c.keys()), "datas", {k: type(c[k]).__name__ for k in ("exp", "iat", "nbf") if k in c},
      "assinatura", len(base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))), "bytes")
PY
  sed 's/^/                     /' "$O/jwt.txt"
fi
echo "extension/desktop    $(c desk1 "$B/extension/desktop") $(loc desk1)"
fav=$(c fav -H 'Accept: application/json' -H "Authorization: Bearer $TOK" "$B/v4/api/configuracao/menu/buscar-favoritos")
echo "buscar-favoritos     $fav $(head -c 120 "$O/fav.body")"
echo "Bearer invalido      $(c favbad -H 'Accept: application/json' -H 'Authorization: Bearer abc.def.ghi' "$B/v4/api/configuracao/menu/buscar-favoritos") $(head -c 100 "$O/favbad.body")"
echo "PUT /v4/logout       $(c logout -H 'Accept: application/json' -H "Authorization: Bearer $TOK" -X PUT "$B/v4/logout") $(head -c 100 "$O/logout.body")"
echo "Bearer apos logout   $(c favpos -H 'Accept: application/json' -H "Authorization: Bearer $TOK" "$B/v4/api/configuracao/menu/buscar-favoritos") $(head -c 100 "$O/favpos.body")"
echo "extension/desktop    $(c desk2 "$B/extension/desktop") $(loc desk2)"
