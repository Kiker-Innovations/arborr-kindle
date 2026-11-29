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

### O que estudar agora e baixar a trilha

Arborr › **O que estudar agora** lista, por pasta, os próximos tópicos já destravados.
Arborr › **Baixar trilha** baixa qualquer trilha sua como livro EPUB para a pasta `Arborr/` do
Kindle.

| O que estudar agora | Baixar trilha (EPUB) | Trilha baixada |
|---|---|---|
| <img src="prints/12-estudar-agora.png" alt="Recomendações por pasta" width="260"> | <img src="prints/13-baixar-trilha.png" alt="Lista de trilhas para baixar em EPUB" width="260"> | <img src="prints/18-trilha-baixada.png" alt="Aviso: trilha salva na pasta Arborr" width="260"> |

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

