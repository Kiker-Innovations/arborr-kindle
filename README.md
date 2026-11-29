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
- **Atualiza sem cabo**: avisa quando sai versão nova e instala pelo próprio Kindle.

O mesmo plugin roda no Kobo, PocketBook e Android (qualquer lugar com KOReader).

## O que ele nunca faz

- **Não liga o Wi-Fi sozinho.** Em segundo plano só envia se já houver rede (ao fechar o livro,
  suspender ou reconectar). As ações do menu pedem a rede como o resto do KOReader.
- **Não apaga no Arborr o que não foi apagado no Kindle.** Apagar um destaque no KOReader apaga
  ele no Arborr no próximo envio; destaques que vieram do My Clippings nunca são apagados pelo plugin.
- **Não guarda a sua senha.** O aparelho recebe um token próprio, que você revoga em
  arborr.com.br/kindle a qualquer momento.
- **Não mexe na sua conta Amazon** nem abre livros com DRM (o KOReader não abre KFX/DRM).

## Instalar — passo a passo

Os prints abaixo são do **KOReader de verdade** num Kindle Paperwhite 10ª geração simulado (tela
1072×1448, 300 ppi, tons de cinza) — ver [como foram feitos](#como-os-prints-foram-feitos).

### 1. KOReader no Kindle

O Kindle precisa estar desbloqueado (jailbreak) para rodar o KOReader. O método depende do modelo e
da versão do firmware: siga o assistente do [KindleModding](https://kindlemodding.org/jailbreaking/).
Com o Kindle desbloqueado e o Wi-Fi ligado, digite na **busca da tela inicial do Kindle**:

```
;kpm update
;kpm install koreader
```

Aparece um atalho "KOReader" na biblioteca; toque nele. (Sem KPM: pacote `kindlehf` para firmware
5.16.3+ pelo [guia oficial](https://github.com/koreader/koreader/wiki/Installation-on-Kindle-devices).)
Desbloquear é por sua conta e risco; não há método público para todo modelo novo. Requer
**KOReader 2024.04 ou mais novo**.

> **E `;kpm install arborr`?** Não existe, e não por falta de pacote: o repositório oficial do KPM
> (que é o que vem configurado no Kindle) **não aceita plugins de KOReader** — os mantenedores
> recusaram esse tipo de pacote ("plugins de KOReader pertencem à AppStore, não ao KPM",
> [KindleModding/repo#4](https://github.com/KindleModding/repo/pull/4)). Os dois caminhos abaixo
> são os que funcionam.

### 2. O plugin

**Pelo computador (USB)**

1. Baixe `arborr.koplugin-<versão>.zip` em
   [Releases](https://github.com/Kiker-Innovations/arborr-kindle/releases/latest) e descompacte.
2. **Feche o KOReader**, ligue o Kindle no computador por USB e copie a pasta `arborr.koplugin`
   inteira (não o zip) para dentro de `koreader/plugins/`:

   ```
   Kindle (USB)
   └── koreader/
       └── plugins/
           ├── ... (plugins que já vêm com o KOReader)
           └── arborr.koplugin/      ← a pasta copiada
               ├── _meta.lua
               ├── main.lua
               ├── arborr_api.lua
               └── arborr_queue.lua
   ```

   | Aparelho | Pasta |
   |---|---|
   | Kindle | `koreader/plugins/` (no aparelho: `/mnt/us/koreader/plugins/`) |
   | Kobo | `.adds/koreader/plugins/` |
   | PocketBook | `applications/koreader/plugins/` |
   | Android | `koreader/plugins/` no armazenamento interno |

3. Ejete o Kindle e abra o KOReader.

**Sem computador (plugin AppStore)**: quem já tem o
[AppStore](https://github.com/omer-faruq/appstore.koplugin) no KOReader procura **arborr** na aba
Plugins e toca em Instalar — ele baixa este repositório (tópico `koreader-plugin`) e reinicia.

### 3. Achar o Arborr no menu

Toque no topo da tela para abrir o menu, aba **Ferramentas** (chave inglesa e chave de fenda).

| Biblioteca do KOReader | Ferramentas › Arborr | Menu do Arborr |
|---|---|---|
| <img src="docs/prints/01-biblioteca.png" alt="Biblioteca do KOReader com Dom Casmurro" width="300"> | <img src="docs/prints/02-menu-ferramentas.png" alt="Aba Ferramentas com o item Arborr" width="300"> | <img src="docs/prints/03-menu-arborr.png" alt="Menu do Arborr com Parear com o Arborr" width="300"> |

Antes de parear, só **Parear com o Arborr** e **Servidor** ficam ativos.

### 4. Parear (sem digitar senha no Kindle)

Toque em **Parear com o Arborr**. O Kindle mostra um código de 8 letras; **Mostrar QR** mostra o
mesmo pedido como QR, para a câmera do celular.

| Código no Kindle | QR (Mostrar QR) |
|---|---|
| <img src="docs/prints/04-parear-codigo.png" alt="Diálogo de pareamento com o código" width="300"> | <img src="docs/prints/05-parear-qr.png" alt="QR do pareamento em tela cheia" width="300"> |

No **celular, já logado no Arborr**, escaneie o QR ou abra `arborr.com.br/dispositivo` e digite o
código. A tela mostra o nome do aparelho que pediu — só aprove se foi você.

| Aprovar no celular | Aprovado | Kindle conectado |
|---|---|---|
| <img src="docs/prints/14-celular-aprovar.png" alt="Tela Conectar Kindle no celular" width="240"> | <img src="docs/prints/15-celular-aprovado.png" alt="Kindle conectado no celular" width="240"> | <img src="docs/prints/06-pareado.png" alt="Aviso Arborr: aparelho conectado no Kindle" width="300"> |

O código vale 10 minutos. Para desconectar: no Kindle, Arborr › Desconectar; no Arborr,
Kindle › Aparelhos (revoga de vez).

## Usar — passo a passo

### Ler, grifar, sincronizar

Abra um livro e grife como sempre (segure numa palavra e arraste). O plugin envia sozinho quando
já há Wi-Fi — ao fechar o livro, suspender o Kindle ou reconectar. **Sincronizar agora** envia na
hora.

| Livro aberto | Trecho grifado (com nota) | Sincronizar agora |
|---|---|---|
| <img src="docs/prints/07-livro-aberto.png" alt="Dom Casmurro aberto no KOReader" width="300"> | <img src="docs/prints/08-destaque.png" alt="Trecho grifado" width="300"> | <img src="docs/prints/09-sincronizado.png" alt="Aviso tudo sincronizado" width="300"> |

### Ligar o livro ao tópico da trilha

Arborr › **Tópico deste livro**. Se o livro ainda não está num tópico, o plugin sugere os tópicos
cujo recurso do tipo **livro** tem título e autor parecidos; tocar num deles faz o vínculo.

| Sugestão de tópico | Livro vinculado |
|---|---|
| <img src="docs/prints/10-topico-sugestao.png" alt="Sugestão: O narrador de Dom Casmurro" width="300"> | <img src="docs/prints/11-topico-vinculado.png" alt="Trilha, tópico, progresso e Concluir tópico" width="300"> |

Daí em diante o grifo, a nota, o progresso e o tempo de leitura aparecem no tópico, em
**Do Kindle**:

<img src="docs/prints/16-web-do-kindle.png" alt="Seção Do Kindle no tópico, no Arborr" width="760">

### Concluir o tópico no fim do livro

Chegou na última página: o KOReader mostra o diálogo de fim de livro e o Arborr pergunta por cima
se pode **concluir o tópico** — marca o livro no checklist do tópico, respeitando a ordem do
checklist e os pré-requisitos da trilha. Também dá para concluir a qualquer hora em
Arborr › Tópico deste livro › **Concluir tópico**.

| Fim do livro | Tópico concluído |
|---|---|
| <img src="docs/prints/21-fim-do-livro.png" alt="Pergunta: concluir o tópico?" width="300"> | <img src="docs/prints/22-topico-concluido.png" alt="Aviso de tópico concluído" width="300"> |

### O que estudar agora e baixar a trilha

Arborr › **O que estudar agora** lista, por pasta, os próximos tópicos já destravados.
Arborr › **Baixar trilha** baixa qualquer trilha sua como livro EPUB para a pasta `Arborr/` do
Kindle.

| O que estudar agora | Baixar trilha (EPUB) | Trilha baixada |
|---|---|---|
| <img src="docs/prints/12-estudar-agora.png" alt="Recomendações por pasta" width="260"> | <img src="docs/prints/13-baixar-trilha.png" alt="Lista de trilhas para baixar em EPUB" width="260"> | <img src="docs/prints/18-trilha-baixada.png" alt="Aviso: trilha salva na pasta Arborr" width="260"> |

### Ler os markdowns da trilha no Kindle

O EPUB da trilha é o conteúdo dos tópicos do Arborr (o markdown de cada um: títulos, listas,
citações) num livro com **um capítulo por tópico**, na ordem dos pré-requisitos. Abre como
qualquer livro: sumário, grifo, dicionário. Baixou de novo depois de editar no Arborr, vem a
versão atual.

| Capítulo de um tópico | Sumário = tópicos da trilha |
|---|---|
| <img src="docs/prints/19-trilha-epub.png" alt="Capítulo do tópico aberto no KOReader" width="300"> | <img src="docs/prints/20-sumario.png" alt="Sumário do EPUB com um capítulo por tópico" width="300"> |

### Atualizar o plugin sem cabo

Instalou uma vez pelo USB, não precisa mais: com Wi-Fi ligado o plugin confere (no máximo uma vez
por dia) se saiu versão nova aqui nas Releases e avisa. Em Ferramentas › Arborr o item vira
**Atualizar Arborr (versão atual → nova)**: ele mostra as novidades, baixa o zip da release, troca a
pasta do plugin e pede para reiniciar o KOReader. Sem aviso, **Procurar atualização** confere na hora.

| Item no menu | Já está na mais nova |
|---|---|
| <img src="docs/prints/03-menu-arborr.png" alt="Menu do Arborr com Procurar atualização" width="300"> | <img src="docs/prints/17-atualizacao.png" alt="Aviso: você já tem a versão mais nova" width="300"> |

A troca é segura: a versão nova é extraída ao lado, conferida e só então entra no lugar; se algo
falhar no meio, a versão atual continua. Configurações, pareamento e fila não são tocados.

### Mais

- **Sincronizar agora** mostra entre parênteses quantos itens ainda estão na fila.
- Apagar um grifo no Kindle apaga ele no Arborr no próximo envio.
- **Servidor** só existe para testar com um Arborr local.

## No Arborr (web)

### Tela Kindle

Em arborr.com.br/kindle ficam os aparelhos pareados (remover revoga o acesso), os livros com
percentual lido, tempo e destaques, e o tópico de cada livro. **Vincular** / **Trocar tópico** liga
um livro a um tópico pelo computador — sugere os parecidos ou deixa escolher trilha e tópico.

| Tela Kindle | Vincular a um tópico |
|---|---|
| <img src="docs/prints/24-web-kindle.png" alt="Tela Kindle e KOReader no Arborr" width="460"> | <img src="docs/prints/27-web-vincular.png" alt="Diálogo Vincular a um tópico" width="380"> |

## Sem instalar o plugin

### Só o progresso (Progress sync do KOReader)

O "Progress sync" nativo do KOReader funciona com o Arborr. Em arborr.com.br/kindle ›
**Gerar credencial**, anote usuário e senha (aparecem uma vez só) e, no KOReader, em
Ferramentas › Progress sync, use o servidor personalizado `https://api.arborr.com.br/kosync`.
Recomendado: sincronizar só ao abrir e fechar o livro. Destaques não vão por esse caminho.

| Credencial no Arborr | Progress sync no KOReader |
|---|---|
| <img src="docs/prints/25-web-progress-sync.png" alt="Credencial do Progress sync" width="380"> | <img src="docs/prints/23-progress-sync.png" alt="Menu Progress sync do KOReader" width="300"> |

### Kindle sem desbloqueio

- **Destaques pelo `My Clippings.txt`:** ligue o Kindle no computador por USB, pegue
  `documents/My Clippings.txt` e importe em arborr.com.br/kindle. O Arborr mostra quantos destaques
  e livros achou antes de importar; reimportar o mesmo arquivo não duplica.
- **Trilha por e-mail (Send to Kindle):** salve o e-mail @kindle.com e aprove o remetente
  `noreply@arborr.com.br` na Amazon (Conteúdo e dispositivos › Preferências › Documentos pessoais).
  Depois, no menu `⋮` de uma trilha: **Enviar ao Kindle** (até 5 por dia) — ou **Baixar EPUB** e
  copie por USB.

<img src="docs/prints/26-web-my-clippings.png" alt="Importar My Clippings.txt com prévia" width="760">

| Menu da trilha | Enviar ao Kindle |
|---|---|
| <img src="docs/prints/28-web-menu-trilha.png" alt="Menu da trilha com Baixar EPUB e Enviar ao Kindle" width="460"> | <img src="docs/prints/29-web-enviar-kindle.png" alt="Diálogo Enviar ao Kindle" width="380"> |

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

### Como os prints foram feitos

`tools/simulador-kindle/` roda o **KOReader oficial** (build Linux da versão fixada) num container,
com a tela do Paperwhite 10ª geração (1072×1448, 300 ppi, tons de cinza, sem teclado), em
português, com este plugin. Um plugin-roteiro (`tutorial.koplugin`, só do simulador) executa os
passos do tutorial e salva cada tela com o print do próprio KOReader; um "celular" aprova o
pareamento pela API. Os prints do celular/navegador saem do Arborr web com Playwright.

```bash
# Arborr local no ar (API + web) e uma conta de teste:
ARBORR_EMAIL=... ARBORR_PASSWORD=... make prints
```

O simulador já pegou dois bugs que só aparecem no KOReader de verdade: o QR saía minúsculo (sem
largura, o `QRMessage` desenha no tamanho nativo) e um `unschedule(nil)` no primeiro grifo.

## Licença

[AGPL-3.0](LICENSE), a mesma do KOReader — o plugin roda dentro dele.
