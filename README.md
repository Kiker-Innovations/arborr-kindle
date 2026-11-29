# Arborr para Kindle (KOReader)

Plugin do [KOReader](https://koreader.rocks) que liga o seu e-reader à sua trilha de estudos no
[Arborr](https://arborr.com.br). Você lê no Kindle; o Arborr acompanha.

- **Destaques e notas** do livro chegam no tópico da trilha ligado a ele (seção "Do Kindle").
- **Progresso e tempo de leitura** aparecem no tópico, perto da estimativa de tempo dele.
- **Fim do livro → concluir o tópico**: o plugin pergunta e marca o livro no checklist do tópico.
- **O que estudar agora**: a próxima recomendação de cada pasta, direto no Kindle.
- **Baixar a trilha em EPUB**: um capítulo por tópico, salvo na pasta `Arborr/` do aparelho.
- **Sem senha no Kindle**: o aparelho mostra um código e um QR; você aprova no celular.
- **Funciona sem rede**: o que não deu para enviar fica numa fila e vai quando houver Wi-Fi.

O mesmo plugin roda no Kobo, PocketBook e Android (qualquer lugar com KOReader).

## O que ele nunca faz

- **Não liga o Wi-Fi sozinho.** Em segundo plano só envia se já houver rede (ao fechar o livro,
  suspender ou reconectar). As ações do menu pedem a rede como o resto do KOReader.
- **Não apaga no Arborr o que não foi apagado no Kindle.** Apagar um destaque no KOReader apaga
  ele no Arborr no próximo envio; destaques que vieram do My Clippings nunca são apagados pelo plugin.
- **Não guarda a sua senha.** O aparelho recebe um token próprio, que você revoga em
  arborr.com.br/kindle a qualquer momento.
- **Não mexe na sua conta Amazon** nem abre livros com DRM (o KOReader não abre KFX/DRM).

## Instalar

### 1. KOReader no Kindle

O Kindle precisa estar desbloqueado (jailbreak) para rodar o KOReader. O método depende do modelo e
da versão do firmware — siga o assistente do [KindleModding](https://kindlemodding.org/jailbreaking/)
e depois instale o KOReader (`;kpm install koreader` na busca do Kindle, ou o pacote `kindlehf`
para firmware 5.16.3+ pelo [guia oficial](https://github.com/koreader/koreader/wiki/Installation-on-Kindle-devices)).
Desbloquear é por sua conta e risco; não há método público para todo modelo novo.

Requer **KOReader 2024.04 ou mais novo** (formato novo de anotações).

### 2. O plugin

1. Baixe `arborr.koplugin-<versão>.zip` em
   [Releases](https://github.com/Kiker-Innovations/arborr-kindle/releases/latest) e descompacte.
2. **Feche o KOReader**, ligue o aparelho no computador por USB e copie a pasta
   `arborr.koplugin` para:

   | Aparelho | Pasta |
   |---|---|
   | Kindle | `koreader/plugins/` (na raiz do USB: `/mnt/us/koreader/plugins/`) |
   | Kobo | `.adds/koreader/plugins/` |
   | PocketBook | `applications/koreader/plugins/` |
   | Android | `koreader/plugins/` no armazenamento interno |

3. Abra o KOReader. O menu **Ferramentas › Arborr** aparece.

Quem usa o plugin "AppStore" do KOReader acha este repositório pelo tópico `koreader-plugin`.

### 3. Parear

Ferramentas › Arborr › **Parear com o Arborr**. O Kindle mostra um código (ex.: `BCDF-GHJK`) e o
botão **Mostrar QR**. No celular, logado no Arborr, escaneie o QR ou abra
`arborr.com.br/dispositivo` e digite o código. Aprove — o Kindle entra sozinho em alguns segundos.

## Usar

- Abra um livro que esteja numa trilha (um recurso do tipo **livro** num tópico). Em
  Ferramentas › Arborr › **Tópico deste livro**, confirme o tópico sugerido (ou vincule em
  arborr.com.br/kindle). Daí em diante, destaques, progresso e tempo vão para aquele tópico.
- **Sincronizar agora** manda a fila na hora; o número entre parênteses é o que está pendente.
- **Servidor** só existe para testar com um Arborr local.

### Sem instalar o plugin

- **Só o progresso:** o "Progress sync" nativo do KOReader funciona com o Arborr. Gere uma
  credencial em arborr.com.br/kindle e use o servidor personalizado `https://api.arborr.com.br/kosync`.
  Recomendado: sincronizar só ao abrir e fechar o livro.
- **Kindle sem desbloqueio:** em arborr.com.br/kindle dá para importar o `My Clippings.txt` (os
  destaques que o próprio Kindle grava) e mandar uma trilha para o Kindle por e-mail (Send to Kindle).

## Limites conhecidos

- O primeiro envio depois de um tempo parado pode demorar alguns segundos (o servidor acorda).
- Dois aparelhos lendo o mesmo livro no mesmo dia: vale o maior tempo, não a soma.
- "Concluir tópico" respeita a ordem do checklist da trilha: se o livro não é o próximo item, o
  Arborr recusa e diz por quê.
- O token do aparelho fica no arquivo de configuração do KOReader (legível por USB). Perdeu o
  aparelho? Remova-o em arborr.com.br/kindle.

## Desenvolver

```bash
make test         # fila offline e cliente HTTP (luajit, sem KOReader)
make lint         # luacheck + invariantes das skills
make zip          # dist/arborr.koplugin-<versão>.zip
make install-mac  # aponta o KOReader do macOS para este repo (extra_plugin_paths)
```

Roteiro no emulador (KOReader para macOS/Linux, mesmo código do Kindle):

1. `make up` no workspace do Arborr (API em `http://localhost:3001`, web em `:5173`).
2. `make install-mac`, abra o KOReader, Ferramentas › Arborr › **Servidor** →
   `http://localhost:3001`.
3. Parear: o QR aponta para `APP_URL/dispositivo` do backend local.
4. Abra um EPUB com o mesmo título de um recurso livro da trilha de exemplo, destaque um trecho,
   feche o livro e confira "Do Kindle" no tópico.

Logs: `crash.log` na pasta do KOReader (linhas `Arborr:`).

## Licença

[AGPL-3.0](LICENSE), a mesma do KOReader — o plugin roda dentro dele.
