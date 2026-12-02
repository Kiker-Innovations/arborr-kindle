# Arborr para Kindle — funcionalidades

Tutorial de cada função do plugin e do Arborr web, com prints do simulador do Kindle Paperwhite
(`tools/simulador-kindle`). Instalação e pareamento estão no [README](../README.md).

## No Kindle (plugin)

### Ler, grifar, sincronizar

Abra um livro e grife como sempre (segure numa palavra e arraste). O plugin envia sozinho quando
já há Wi-Fi — ao fechar o livro, suspender o Kindle ou reconectar. **Sincronizar agora** envia na
hora.

| Livro aberto | Trecho grifado (com nota) | Sincronizar agora |
|---|---|---|
| <img src="prints/07-livro-aberto.png" alt="Dom Casmurro aberto no KOReader" width="300"> | <img src="prints/08-destaque.png" alt="Trecho grifado" width="300"> | <img src="prints/09-sincronizado.png" alt="Aviso tudo sincronizado" width="300"> |

### Ligar o livro ao tópico da trilha

Arborr › **Tópico deste livro**. Se o livro ainda não está num tópico, o plugin sugere os tópicos
cujo recurso do tipo **livro** tem título e autor parecidos; tocar num deles faz o vínculo.

| Sugestão de tópico | Livro vinculado |
|---|---|
| <img src="prints/10-topico-sugestao.png" alt="Sugestão: O narrador de Dom Casmurro" width="300"> | <img src="prints/11-topico-vinculado.png" alt="Trilha, tópico, progresso e Concluir tópico" width="300"> |

Daí em diante o grifo, a nota, o progresso e o tempo de leitura aparecem no tópico, em
**Do Kindle**:

<img src="prints/16-web-do-kindle.png" alt="Seção Do Kindle no tópico, no Arborr" width="760">

### Concluir o tópico no fim do livro

Chegou na última página: o KOReader mostra o diálogo de fim de livro e o Arborr pergunta por cima
se pode **concluir o tópico** — marca o livro no checklist do tópico, respeitando a ordem do
checklist e os pré-requisitos da trilha. Também dá para concluir a qualquer hora em
Arborr › Tópico deste livro › **Concluir tópico**.

| Fim do livro | Tópico concluído |
|---|---|
| <img src="prints/21-fim-do-livro.png" alt="Pergunta: concluir o tópico?" width="300"> | <img src="prints/22-topico-concluido.png" alt="Aviso de tópico concluído" width="300"> |

### Navegar pelas suas trilhas (Abrir trilhas)

Ferramentas › Arborr › **Abrir trilhas** abre o Arborr em tela cheia, no jeito do próprio KOReader:
lista paginada (nada de rolar em e-ink), as teclas de virar página passam as páginas, girar a tela
refaz o layout, e o tamanho de letra e "itens por página" são os que você já escolheu no KOReader.
Dá para pôr num gesto: Configurações › Gestos › **Arborr: abrir trilhas**.

- **Início**: a sua sequência de dias, "Continuar" (o último tópico que você abriu), "Estudar agora"
  (a recomendação de cada pasta, que vem do grafo de conhecimento dela) e as pastas com quantos
  tópicos você já concluiu. Depois, **Buscar nas trilhas** e **Atualizar do Arborr** (manda a fila e baixa pastas e trilhas de novo). O subtítulo diz quando
  foi a última atualização e se há ações esperando rede.
- **Pasta** → o **Grafo de conhecimento** da pasta (abaixo), subpastas e trilhas, cada uma com
  `concluídos/total · %`.
- **Trilha** → o progresso com o tempo que falta, **Ver** (filtro e ordem, abaixo), "Próximo" (o
  primeiro tópico destravado que falta), as categorias (em negrito, com o progresso delas) e os
  tópicos. O estado está escrito ao lado: **✓ Concluído**, **◐ Em andamento**,
  **○ Não iniciado** ou **Travado** (falta um pré-requisito) — nunca só um símbolo.
- **Voltar**: a seta no canto de baixo, a tecla Voltar, ou o X do título (sobe um nível; no Início,
  fecha). O ◐ do título liga e desliga o modo escuro (abaixo).

| Início | Pasta | Trilha | Categoria |
|---|---|---|---|
| <img src="prints/30-inicio.png" alt="Início: Estudar agora e pastas com progresso" width="220"> | <img src="prints/31-pasta.png" alt="Pasta com a trilha e o progresso" width="220"> | <img src="prints/32-trilha.png" alt="Trilha: Próximo, categorias e tópicos com estado em texto" width="220"> | <img src="prints/33-grupo.png" alt="Tópicos dentro de uma categoria" width="220"> |

### Ler o conteúdo de um tópico

Toque num tópico: o conteúdo dele (o markdown escrito no Arborr — títulos, listas, negrito,
citações) abre formatado, com o estado, a estimativa e a trilha no topo, e o checklist no fim.
**Localizar** busca no texto; as setas vão ao começo e ao fim. No KOReader anterior a 2026.07 o
markdown aparece como texto simples.

<img src="prints/34-topico.png" alt="Conteúdo do tópico Escalas Maiores e Menores formatado" width="300">

### Modo claro e modo escuro

Um toque no **◐** do canto esquerdo do título (Início, pastas, trilhas e checklist) troca entre
texto escuro em fundo claro e texto claro em fundo escuro. Dentro de um tópico, o botão
**Modo escuro** / **Modo claro** no rodapé faz o mesmo e sempre diz para qual modo vai. É o "Modo
noturno" do próprio KOReader: vale para a tela toda (biblioteca e livros também), fica salvo ao
desligar o Kindle e pode ser trocado também pelo menu do KOReader ou por um gesto — o botão do
tópico acompanha.

| Trilha no modo escuro | Tópico no modo escuro |
|---|---|
| <img src="prints/45-modo-escuro.png" alt="Lista da trilha em texto claro sobre fundo escuro, com o ícone de contraste no título" width="300"> | <img src="prints/46-topico-escuro.png" alt="Conteúdo do tópico no modo escuro com o botão Modo claro no rodapé" width="300"> |

### Marcar status e checklist

No rodapé do tópico, o primeiro botão depende do tópico — igual ao Arborr web:

- **Checklist n/m** (tópico com recursos): marque na ordem; toque de novo no último para desmarcar.
  O status do tópico sai do checklist (todos marcados = concluído).
- **Status** (tópico sem recursos): Não iniciado, Em andamento ou Concluído. Tópico travado só pode
  voltar para "Não iniciado" — a caixa diz qual pré-requisito falta.

| Checklist | Marcado | Status | Trilha atualizada |
|---|---|---|---|
| <img src="prints/35-checklist.png" alt="Checklist do tópico" width="220"> | <img src="prints/36-checklist-marcado.png" alt="Item do checklist marcado" width="220"> | <img src="prints/37-status.png" alt="Escolher o status do tópico" width="220"> | <img src="prints/38-trilha-atualizada.png" alt="Trilha com o tópico concluído e o seguinte destravado" width="220"> |

Concluir um tópico destrava os que dependiam dele na hora — e conta na sua sequência de estudo.

### Grafo de conhecimento da pasta

O grafo que o Arborr web gera para a pasta vira páginas ligadas no Kindle — sem desenho: cada
conceito é uma página, e cada ligação é um item que você toca para seguir. Na pasta, o primeiro
item é **Grafo de conhecimento**, com quantos conceitos ele tem e quando foi gerado (ou "não
gerado": aí o Kindle diz para gerar no Arborr web — falta de Wi-Fi nunca aparece como "sem grafo").

- **Índice**: **Estudar agora** (os próximos passos, com o motivo — "Concluir isto libera 1
  conceito"), **Pontes entre trilhas** (conceitos que ligam duas ou mais trilhas) e todos os
  conceitos por estado: disponíveis, em andamento, travados e concluídos, cada um com quantas
  conexões tem. Conceitos ocultos no web não aparecem (o índice diz quantos são).
- **Conceito**: o estado na primeira linha (travado diz o que falta), a descrição e a sua nota,
  **Está nas trilhas** (toque abre o tópico), **Depende de**, **Libera** e **Relacionado**, cada um
  com o motivo da ligação. Tocar num conceito abre a página dele — o subtítulo mostra o caminho e
  Voltar refaz o caminho. **Segure** uma ligação para ler a explicação completa ("Por quê?").
- **Estudar agora** do Início abre direto o tópico do conceito (ou a página do conceito, se ele está
  em mais de um tópico).
- O estado dos conceitos é calculado pelo Arborr. Depois de marcar algo no Kindle, o grafo é
  baixado de novo assim que houver Wi-Fi; sem Wi-Fi, o subtítulo avisa **"pode estar
  desatualizado"**. Curadoria (fixar, esconder, editar ligações) e gerar o grafo são só no web.

| Pasta | Índice do grafo | Conceito | Por quê? |
|---|---|---|---|
| <img src="prints/47-pasta-grafo.png" alt="Pasta com o item Grafo de conhecimento" width="220"> | <img src="prints/48-grafo-indice.png" alt="Índice: estudar agora, pontes e conceitos por estado" width="220"> | <img src="prints/49-conceito.png" alt="Conceito: estado, trilhas, depende de, libera, relacionado" width="220"> | <img src="prints/50-conceito-porque.png" alt="Explicação de uma ligação" width="220"> |

### Conexões, notas e "Continuar lendo" no tópico

O tópico mostra no topo o estado, a **estimativa** e a **prioridade** por extenso, e no fim as
**suas notas**. Embaixo, três botões novos:

- **Conexões** → do que ele depende, o que ele libera e os sugeridos (as ligações da trilha), os
  **conceitos** do grafo da pasta ligados a ele e **Conecta com**: tópicos de outras trilhas ligados
  por esses conceitos. (O grafo da pasta precisa ter sido aberto ou baixado uma vez.)
- **Notas** → editor em tela cheia. Salvar funciona sem Wi-Fi: a nota entra na fila e vai para o
  Arborr quando houver rede. Só as notas do tópico são editadas daqui; título e conteúdo, só no web.
- **Continuar lendo** (aparece quando um livro deste Kindle está ligado ao tópico) → abre o livro no
  leitor, onde você parou. Se o arquivo não está mais no aparelho, o Kindle diz qual era e onde
  estava.

| Conexões | Editar notas | Tópico com notas | Continuar lendo | Livro aberto |
|---|---|---|---|---|
| <img src="prints/51-topico-conexoes.png" alt="Conexões: depende de, libera, conceitos e conecta com" width="180"> | <img src="prints/52-notas-editar.png" alt="Editor de notas em tela cheia" width="180"> | <img src="prints/53-topico-notas.png" alt="Fim do tópico com Suas notas" width="180"> | <img src="prints/61-continuar-lendo.png" alt="Tópico com estimativa, prioridade e o botão Continuar lendo" width="180"> | <img src="prints/62-livro-pelo-topico.png" alt="O livro aberto no leitor" width="180"> |

### Ver a trilha: filtro e ordem de estudo

Na trilha, o item **Ver** escolhe o que aparece — **Todos**, **Pendentes**, **Modo foco** (só os
pendentes que já estão destravados) ou **Concluídos** — e a ordem: a **do quadro** (a do web, com
as categorias) ou a **de estudo** (pelos pré-requisitos, a mesma do EPUB, numerada). A escolha
fica guardada para as próximas vezes. A primeira linha da trilha mostra o progresso e quanto tempo
falta (a soma das estimativas dos tópicos não concluídos).

| Ver | Ordem de estudo |
|---|---|
| <img src="prints/54-trilha-ver.png" alt="Opções de filtro e ordem da trilha" width="260"> | <img src="prints/55-trilha-estudo.png" alt="Trilha em ordem de estudo, numerada" width="260"> |

### Só baixa o que você abre — e você apaga quando quiser

Para não encher o armazenamento do Kindle, nada é baixado em lote:

- Abrir uma **trilha** guarda só a estrutura dela (a lista de tópicos, estados, checklist e
  ligações — poucos KB).
- O **conteúdo (markdown) de um tópico** é baixado na hora em que você toca nele, e fica guardado
  para ler de novo sem Wi-Fi. Os outros tópicos da trilha não são baixados.
- O **grafo de conhecimento** de uma pasta é baixado quando você toca em "Grafo de conhecimento".

Para liberar espaço, **segure** o tópico (ou o item "Grafo de conhecimento" da pasta) e escolha
**Apagar do Kindle**. O Kindle confirma dizendo o que vai apagar: só a cópia deste aparelho — o
tópico e o grafo continuam no Arborr, e voltam a ser baixados quando você abrir de novo com Wi-Fi.
"Apagar do Kindle" só aparece no que está guardado; **Excluir tópico do Arborr** (abaixo) é outra
coisa e fica por último.

| Segurar o tópico | Apagar o conteúdo | Apagar o grafo da pasta |
|---|---|---|
| <img src="prints/63-segurar-topico-apagar.png" alt="Ações do tópico com Apagar do Kindle" width="260"> | <img src="prints/64-apagar-conteudo.png" alt="Confirmação: apagar do Kindle o conteúdo do tópico" width="260"> | <img src="prints/65-apagar-grafo.png" alt="Confirmação: apagar do Kindle o grafo da pasta" width="260"> |

### Buscar

**Buscar nas trilhas** (Início) procura a palavra nos títulos das trilhas que você já abriu e no
conteúdo dos tópicos que você já leu no Kindle — funciona sem Wi-Fi.

| Buscar | Resultados |
|---|---|
| <img src="prints/56-busca.png" alt="Diálogo de busca" width="260"> | <img src="prints/57-busca-resultados.png" alt="Tópicos encontrados, com trilha e onde achou" width="260"> |

### Sequência de dias

O Início mostra quantos dias seguidos você concluiu pelo menos um tópico (em qualquer trilha) e
quantos tópicos concluiu nos últimos 7 dias. Atualiza quando o Início atualiza com Wi-Fi.

<img src="prints/59-inicio-sequencia.png" alt="Início com a sequência de dias" width="300">

### Excluir um tópico

Segure o dedo num tópico (ou use **Excluir tópico** dentro dele). O Kindle pede confirmação, com o
nome do tópico: excluir apaga também o checklist e as conexões dele, aqui e no Arborr, e **não dá
para desfazer**. Trilhas e pastas só são excluídas no Arborr web.

| Segurar o tópico | Confirmar | Excluído |
|---|---|---|
| <img src="prints/39-segurar-topico.png" alt="Ações do tópico: abrir, status, excluir" width="260"> | <img src="prints/40-excluir-confirmar.png" alt="Confirmação de exclusão do tópico" width="260"> | <img src="prints/41-excluido.png" alt="Trilha sem o tópico excluído" width="260"> |

### Sem Wi-Fi

Toda trilha que você abriu fica guardada no Kindle: dá para navegar sem rede e ler os tópicos que
você já abriu (tópico nunca aberto pede o Wi-Fi). Marcar status,
checklist ou excluir sem rede funciona do mesmo jeito — a tela muda na hora e a ação entra numa
fila, em ordem; o Início avisa "Sem Wi-Fi · N na fila". Ela vai sozinha quando o Wi-Fi já estiver
ligado (o plugin nunca liga o Wi-Fi), ou em **Sincronizar agora**. Se nesse meio-tempo a trilha
mudou no web e a ação não vale mais (ex.: um pré-requisito foi desmarcado), o Arborr recusa, o
Kindle mostra o motivo e baixa a trilha de novo. Uma nota recusada aparece inteira na mensagem,
para você não perder o texto.

O grafo da pasta também fica guardado; depois de uma ação sem Wi-Fi, ele avisa que pode estar
desatualizado até a próxima sincronização.

| Fila sem Wi-Fi | Grafo desatualizado |
|---|---|
| <img src="prints/42-sem-wifi-fila.png" alt="Início sem Wi-Fi com 1 ação na fila" width="300"> | <img src="prints/60-grafo-desatualizado.png" alt="Grafo sem Wi-Fi: pode estar desatualizado" width="300"> |

### No Arborr web

O que você faz no Kindle aparece no Arborr: a trilha, o painel e as pastas recarregam sozinhos
quando você volta para a aba (sem F5). Abaixo, a trilha no web depois do roteiro acima: checklist
de "Escalas" marcado, "Formação de Acordes" concluído (pela fila sem Wi-Fi) e o rascunho excluído.

<img src="prints/43-web-reflete-kindle.png" alt="Trilha no Arborr web refletindo as ações feitas no Kindle" width="760">

### Baixar a trilha em EPUB

Segure o dedo numa trilha: **Baixar EPUB** salva a trilha inteira como livro na pasta `Arborr/` do
Kindle (**Atualizar trilha** baixa de novo o que mudou no web).

| Segurar a trilha | Trilha baixada |
|---|---|
| <img src="prints/44-segurar-trilha.png" alt="Ações da trilha: atualizar e baixar EPUB" width="300"> | <img src="prints/18-trilha-baixada.png" alt="Aviso: trilha salva na pasta Arborr" width="300"> |

### Telas de todos os Kindles

O navegador usa os tamanhos do KOReader (escalados pela tela), então se ajusta do Kindle Basic ao
Scribe. Abaixo, as mesmas telas num Kindle Basic (600×800, 167 ppi) e num Paperwhite 12ª geração
(1264×1680, 300 ppi):

| Basic — Início | Basic — Tópico | Paperwhite 12 — Trilha | Paperwhite 12 — Tópico |
|---|---|---|---|
| <img src="prints/30-inicio-basic.png" alt="Início no Kindle Basic" width="200"> | <img src="prints/34-topico-basic.png" alt="Tópico no Kindle Basic" width="200"> | <img src="prints/32-trilha-pw12.png" alt="Trilha no Paperwhite 12" width="220"> | <img src="prints/34-topico-pw12.png" alt="Tópico no Paperwhite 12" width="220"> |

| Basic — Conceito | Paperwhite 12 — Grafo em modo escuro |
|---|---|
| <img src="prints/49-conceito-basic.png" alt="Página do conceito no Kindle Basic" width="200"> | <img src="prints/48-grafo-indice-pw12.png" alt="Índice do grafo em modo escuro no Paperwhite 12" width="220"> |

### Ler os markdowns da trilha no Kindle

O EPUB da trilha é o conteúdo dos tópicos do Arborr (o markdown de cada um: títulos, listas,
citações) num livro com **um capítulo por tópico**, na ordem dos pré-requisitos. Abre como
qualquer livro: sumário, grifo, dicionário. Baixou de novo depois de editar no Arborr, vem a
versão atual.

| Capítulo de um tópico | Sumário = tópicos da trilha |
|---|---|
| <img src="prints/19-trilha-epub.png" alt="Capítulo do tópico aberto no KOReader" width="300"> | <img src="prints/20-sumario.png" alt="Sumário do EPUB com um capítulo por tópico" width="300"> |

### Atualizar o plugin sem cabo

Instalou uma vez pelo USB, não precisa mais: com Wi-Fi ligado o plugin confere (no máximo uma vez
por dia) se saiu versão nova aqui nas Releases e avisa. Em Ferramentas › Arborr o item vira
**Atualizar Arborr (versão atual → nova)**: ele mostra as novidades, baixa o zip da release, troca a
pasta do plugin e pede para reiniciar o KOReader. Sem aviso, **Procurar atualização** confere na hora.

| Item no menu | Já está na mais nova |
|---|---|
| <img src="prints/03-menu-arborr.png" alt="Menu do Arborr com Procurar atualização" width="300"> | <img src="prints/17-atualizacao.png" alt="Aviso: você já tem a versão mais nova" width="300"> |

A troca é segura: a versão nova é extraída ao lado, conferida e só então entra no lugar; se algo
falhar no meio, a versão atual continua. Configurações, pareamento e fila não são tocados.

### Mais

- **Sincronizar agora** mostra entre parênteses quantos itens ainda estão na fila (livros e ações).
- Apagar um grifo no Kindle apaga ele no Arborr no próximo envio.
- **Servidor** só existe para testar com um Arborr local.

## No Arborr (web)

### Tela Kindle

Em arborr.com.br/kindle ficam os aparelhos pareados (remover revoga o acesso), os livros com
percentual lido, tempo e destaques, e o tópico de cada livro. **Vincular** / **Trocar tópico** liga
um livro a um tópico pelo computador — sugere os parecidos ou deixa escolher trilha e tópico.

| Tela Kindle | Vincular a um tópico |
|---|---|
| <img src="prints/24-web-kindle.png" alt="Tela Kindle e KOReader no Arborr" width="460"> | <img src="prints/27-web-vincular.png" alt="Diálogo Vincular a um tópico" width="380"> |

## Sem instalar o plugin

### Só o progresso (Progress sync do KOReader)

O "Progress sync" nativo do KOReader funciona com o Arborr. Em arborr.com.br/kindle ›
**Gerar credencial**, anote usuário e senha (aparecem uma vez só) e, no KOReader, em
Ferramentas › Progress sync, use o servidor personalizado `https://api.arborr.com.br/kosync`.
Recomendado: sincronizar só ao abrir e fechar o livro. Destaques não vão por esse caminho.

| Credencial no Arborr | Progress sync no KOReader |
|---|---|
| <img src="prints/25-web-progress-sync.png" alt="Credencial do Progress sync" width="380"> | <img src="prints/23-progress-sync.png" alt="Menu Progress sync do KOReader" width="300"> |

### Kindle sem desbloqueio

- **Destaques pelo `My Clippings.txt`:** ligue o Kindle no computador por USB, pegue
  `documents/My Clippings.txt` e importe em arborr.com.br/kindle. O Arborr mostra quantos destaques
  e livros achou antes de importar; reimportar o mesmo arquivo não duplica.
- **Trilha por e-mail (Send to Kindle):** salve o e-mail @kindle.com e aprove o remetente
  `noreply@arborr.com.br` na Amazon (Conteúdo e dispositivos › Preferências › Documentos pessoais).
  Depois, no menu `⋮` de uma trilha: **Enviar ao Kindle** (até 5 por dia) — ou **Baixar EPUB** e
  copie por USB.

<img src="prints/26-web-my-clippings.png" alt="Importar My Clippings.txt com prévia" width="760">

| Menu da trilha | Enviar ao Kindle |
|---|---|
| <img src="prints/28-web-menu-trilha.png" alt="Menu da trilha com Baixar EPUB e Enviar ao Kindle" width="460"> | <img src="prints/29-web-enviar-kindle.png" alt="Diálogo Enviar ao Kindle" width="380"> |

