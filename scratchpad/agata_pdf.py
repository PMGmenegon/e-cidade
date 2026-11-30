#!/usr/bin/env python3
"""Pede uma tela Agata no 7.4 (:8080) e no 8.5 (:8085) com a mesma sessao, segue o redirecionamento
(Location ou location.href do db_redireciona) ate o arquivo gerado e compara os dois arquivos:
tipo, paginas e texto do pdftotext (com datas/horas normalizadas).
Uso (da raiz do repo): SID=<sessao de 40 caracteres> python3 scratchpad/agata_pdf.py '<tela.php?query>' [dir_saida]"""
import os, re, sys, subprocess, urllib.request, urllib.parse, hashlib

SID = os.environ["SID"]
URL = sys.argv[1]
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "ecidade", "tmp", "agata_pdf")
os.makedirs(OUT, exist_ok=True)

class NoRedir(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k): return None
op = urllib.request.build_opener(NoRedir)

SESS = f"/var/lib/php/sessions/sess_{SID}"
BKP = "/tmp/agata_pdf_sess.bkp"
subprocess.run(["docker","exec","-u","root","ecidade_php74","cp",SESS,BKP], check=True)

def restore():
    subprocess.run(["docker","exec","-u","root","ecidade_php74","sh","-c",
                    f"cp {BKP} {SESS}; chown www-data:www-data {SESS}; chmod 600 {SESS}"], check=True)

def get(port, path):
    restore()
    req = urllib.request.Request(f"http://localhost:{port}/{path.lstrip('/')}",
                                 headers={"Cookie": f"ECIDADEWINDOWMAIN={SID}"})
    try:
        r = op.open(req, timeout=300); return r.status, dict(r.headers), r.read()
    except urllib.error.HTTPError as e:
        return e.code, dict(e.headers), e.read()

RX_JS = re.compile(rb"""location(?:\.href)?\s*=\s*['"]([^'"]+)['"]""")

def segue(port):
    path, trilha = URL, []
    for _ in range(5):
        st, h, b = get(port, path)
        trilha.append(f"{st} {path[:90]}")
        loc = h.get("Location")
        if not loc and st == 200 and len(b) < 4000:
            m = RX_JS.search(b)
            if m: loc = m.group(1).decode("latin1")
        if not loc or "db_erros.php" in loc:
            if loc: trilha.append("-> " + urllib.parse.unquote(loc)[:160])
            return trilha, b
        path = loc
    return trilha, b

def resumo(tag, b):
    p = os.path.join(OUT, f"{re.sub(r'[^A-Za-z0-9]+','_',URL)[:60]}_{tag}")
    open(p, "wb").write(b)
    tipo = subprocess.run(["file", "-b", p], capture_output=True, text=True).stdout.strip()[:60]
    if b[:4] != b"%PDF":
        return tipo, None, hashlib.md5(b).hexdigest(), p
    pags = re.search(r"Pages:\s+(\d+)", subprocess.run(["pdfinfo", p], capture_output=True, text=True).stdout)
    txt = subprocess.run(["pdftotext", "-layout", p, "-"], capture_output=True).stdout
    txt = re.sub(rb"\d{2}/\d{2}/\d{4}|\d{2}:\d{2}(:\d{2})?", b"<DT>", txt)
    open(p + ".txt", "wb").write(txt)
    return tipo, pags and pags.group(1), hashlib.md5(txt).hexdigest(), p

r = {}
for tag, port in (("74", 8080), ("85", 8085)):
    trilha, b = segue(port)
    r[tag] = resumo(tag, b)
    print(f"[{tag}] " + " | ".join(trilha))
    print(f"     tipo={r[tag][0]} paginas={r[tag][1]} bytes={len(b)} md5_texto={r[tag][2]}")
print("IGUAL" if r["74"][1:3] == r["85"][1:3] else "DIFERENTE", "->", r["74"][3], r["85"][3])
