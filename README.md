# Arborr para Kindle (KOReader)

Plugin do [KOReader](https://koreader.rocks) que liga o seu e-reader à sua trilha de estudos no
[Arborr](https://arborr.com.br). Você lê no Kindle; o Arborr acompanha.

- **Destaques e notas** do livro chegam no tópico da trilha ligado a ele (seção "Do Kindle").
- **Progresso e tempo de leitura** aparecem no tópico, perto da estimativa de tempo dele.
- **Fim do livro → concluir o tópico**: o plugin pergunta e marca o livro no checklist do tópico.
- **Suas trilhas no Kindle**: pastas → trilhas → tópicos, com o conteúdo de cada tópico formatado,
  o que estudar agora e o próximo tópico de cada trilha.
- **Status, checklist e excluir tópico pelo Kindle**, refletidos no Arborr web — inclusive sem
  Wi-Fi (a ação espera na fila).
- **Baixar a trilha em EPUB**: um capítulo por tópico, salvo na pasta `Arborr/` do aparelho.
- **Sem senha no Kindle**: o aparelho mostra um código e um QR; você aprova no celular.
- **Funciona sem rede**: o que não deu para enviar fica numa fila e vai quando houver Wi-Fi.
- **Atualiza sem cabo**: avisa quando sai versão nova e instala pelo próprio Kindle.

O mesmo plugin roda no Kobo, PocketBook e Android (qualquer lugar com KOReader).

## Instalar — passo a passo

Os prints abaixo são do **KOReader de verdade** num Kindle Paperwhite 10ª geração simulado (tela
1072×1448, 300 ppi, tons de cinza) — ver [como foram feitos](docs/desenvolver.md#como-os-prints-foram-feitos).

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
               ├── arborr_browser.lua
               ├── arborr_queue.lua
               ├── arborr_trail.lua
               └── arborr_update.lua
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
| <img src="docs/prints/01-biblioteca.png" alt="Biblioteca do KOReader com Dom Casmurro" width="300"> | <img src="docs/prints/02-menu-ferramentas.png" alt="Aba Ferramentas com o item Arborr" width="300"> | <img src="docs/prints/03-menu-arborr.png" alt="Menu do Arborr com Abrir trilhas e Parear com o Arborr" width="300"> |

Antes de parear, só **Parear com o Arborr**, **Procurar atualização** e **Servidor** ficam ativos.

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

### 5. Abrir suas trilhas

Ferramentas › Arborr › **Abrir trilhas**: suas pastas, trilhas e tópicos, com o que estudar agora.
Toque numa pasta, numa trilha, num tópico para ler — [tutorial completo](docs/funcionalidades.md#navegar-pelas-suas-trilhas-abrir-trilhas).

<img src="docs/prints/30-inicio.png" alt="Início do Arborr no Kindle: Estudar agora e pastas" width="300">

## Usar

Navegar pelas trilhas, ler um tópico, status e checklist, excluir tópico, sem Wi-Fi, ler, grifar e
sincronizar, ligar livro a tópico, concluir tópico, baixar a trilha em EPUB, atualizar sem cabo, tela Kindle no Arborr, Progress sync, My
Clippings e Send to Kindle: **[tutorial de cada funcionalidade, com prints](docs/funcionalidades.md)**.

## Mais documentação

- [Funcionalidades — tutorial com prints](docs/funcionalidades.md)
- [Garantias e limites](docs/garantias-e-limites.md): o que o plugin nunca faz e limites conhecidos
- [Desenvolver](docs/desenvolver.md): testes, simulador, prints e release

## Licença

[AGPL-3.0](LICENSE), a mesma do KOReader — o plugin roda dentro dele.
