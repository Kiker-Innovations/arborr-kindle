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
