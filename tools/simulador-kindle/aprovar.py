"""O "celular" do simulador: espera o código que o KOReader mostrou (o roteiro grava em
<out>/code.txt), dá tempo para os prints do código e do QR, e aprova como a pessoa faria em
arborr.com.br/dispositivo — pela mesma API, logado com a conta de teste local.

Uso: ARBORR_EMAIL=... ARBORR_PASSWORD=... python3 aprovar.py <out> [api]"""
import json
import os
import sys
import time
import urllib.request

OUT = sys.argv[1]
API = sys.argv[2] if len(sys.argv) > 2 else "http://127.0.0.1:3101"


def post(path, body, token=None):
    headers = {"content-type": "application/json"}
    if token:
        headers["authorization"] = f"Bearer {token}"
    req = urllib.request.Request(API + path, data=json.dumps(body).encode(), headers=headers, method="POST")
    with urllib.request.urlopen(req) as res:
        return json.loads(res.read())


path = os.path.join(OUT, "code.txt")
for _ in range(600):
    if os.path.exists(path):
        break
    time.sleep(0.5)
else:
    sys.exit("o KOReader não pediu código")

code = open(path).read().strip()
time.sleep(15)  # prints do código e do QR antes de aprovar
token = post("/api/auth/login", {"email": os.environ["ARBORR_EMAIL"], "password": os.environ["ARBORR_PASSWORD"]})["accessToken"]
post("/api/devices/approve", {"userCode": code, "approve": True}, token)
print(f"aprovado: {code}")
