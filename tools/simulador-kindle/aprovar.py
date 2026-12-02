"""O "celular" do simulador: espera o código que o KOReader mostrou (o roteiro grava em
<out>/code.txt), dá tempo para os prints do código e do QR, e aprova como a pessoa faria em
arborr.com.br/dispositivo — pela mesma API, logado com a conta de teste local.

Uso: ARBORR_EMAIL=... ARBORR_PASSWORD=... python3 aprovar.py <out> [api]
     ARBORR_EMAIL=... ARBORR_PASSWORD=... python3 aprovar.py --preparar [api]
       (zera a conta de teste: livros, aparelhos e livro marcado no checklist — prints reproduzíveis)"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

OUT = sys.argv[1]
API = sys.argv[2] if len(sys.argv) > 2 else "http://127.0.0.1:3101"


def call(method, path, body=None, token=None):
    headers = {"content-type": "application/json"} if body is not None else {}
    if token:
        headers["authorization"] = f"Bearer {token}"
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, headers=headers, method=method)
    with urllib.request.urlopen(req) as res:
        return json.loads(res.read())


def post(path, body, token=None):
    return call("POST", path, body, token)


DEMO_MD = """Escala é uma sequência de notas em ordem de altura. Toda escala **maior** segue o padrão
de tons (T) e semitons (S): **T – T – S – T – T – T – S**.

## Maior × menor natural

- **Maior**: som "aberto", estável. Ex.: Dó maior — C D E F G A B.
- **Menor natural**: começa no 6º grau da maior relativa. Ex.: Lá menor — A B C D E F G.
- A relativa menor tem as **mesmas notas** e outra tônica.

## Pratique

1. Toque Dó maior subindo e descendo, devagar.
2. Cante a escala falando o nome das notas.
3. Repita em Sol maior: a única nota alterada é o *Fá sustenido*.

> Dica: memorize o padrão, não as notas — ele vale para todas as tonalidades."""


def login():
    return post("/api/auth/login", {"email": os.environ["ARBORR_EMAIL"], "password": os.environ["ARBORR_PASSWORD"]})["accessToken"]


if OUT == "--preparar":
    token = login()
    for book in call("GET", "/api/books", token=token):
        call("DELETE", f"/api/books/{book['id']}", token=token)
    for device in call("GET", "/api/devices", token=token)["devices"]:
        call("DELETE", f"/api/devices/{device['id']}", token=token)
    for rm in call("GET", "/api/roadmaps", token=token):
        for res in call("GET", f"/api/roadmaps/{rm['id']}/graph", token=token)["resources"]:
            if res["type"] == "book" and res["checked"] and rm["title"].startswith("Literatura"):
                try:
                    post(f"/api/roadmaps/{rm['id']}/resources/{res['id']}/check", {"checked": False}, token)
                except urllib.error.HTTPError:
                    pass
    # Navegador: a trilha de teoria musical volta ao estado do seed (o roteiro marca o checklist
    # de "Escalas", muda o status de "Formação" e exclui o "Rascunho" — que nasce de novo aqui).
    for rm in call("GET", "/api/roadmaps", token=token):
        if not rm["title"].startswith("Fundamentos de Teoria"):
            continue
        rid = rm["id"]
        g = call("GET", f"/api/roadmaps/{rid}/graph", token=token)
        by_label = {n["label"]: n for n in g["nodes"]}
        escalas = by_label.get("Escalas Maiores e Menores")
        if escalas:
            for res in g["resources"]:
                if res["nodeId"] == escalas["id"] and res["checked"]:
                    call("PATCH", f"/api/roadmaps/{rid}/resources/{res['id']}", {"checked": False}, token)
            call("PATCH", f"/api/roadmaps/{rid}/nodes/{escalas['id']}", {"status": "in_progress", "content": DEMO_MD}, token)
        formacao = by_label.get("Formação de Acordes e Tríades")
        if formacao:
            call("PATCH", f"/api/roadmaps/{rid}/nodes/{formacao['id']}", {"status": "not_started"}, token)
        if "Rascunho — pode excluir" not in by_label:
            post(f"/api/roadmaps/{rid}/nodes", {"roadmapId": rid, "label": "Rascunho — pode excluir",
                                                "content": "Tópico criado só para o tutorial de excluir."}, token)
    print("conta de teste zerada")
    sys.exit(0)


path = os.path.join(OUT, "code.txt")
for _ in range(600):
    if os.path.exists(path):
        break
    time.sleep(0.5)
else:
    sys.exit("o KOReader não pediu código")

code = open(path).read().strip()
time.sleep(15)  # prints do código e do QR antes de aprovar
token = login()
post("/api/devices/approve", {"userCode": code, "approve": True}, token)
print(f"aprovado: {code}")
