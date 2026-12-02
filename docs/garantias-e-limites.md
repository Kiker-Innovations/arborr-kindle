# Arborr para Kindle — garantias e limites

O que o plugin nunca faz e os limites conhecidos. Instalação no [README](../README.md).

## O que ele nunca faz

- **Não liga o Wi-Fi sozinho.** Em segundo plano só envia se já houver rede (ao fechar o livro,
  suspender ou reconectar). As ações do menu pedem a rede como o resto do KOReader.
- **Não apaga no Arborr o que não foi apagado no Kindle.** Apagar um destaque no KOReader apaga
  ele no Arborr no próximo envio; destaques que vieram do My Clippings nunca são apagados pelo plugin.
- **Não mistura contas.** Desconectar (ou trocar o servidor) apaga do Kindle as trilhas guardadas e
  as ações que ainda estavam na fila.
- **Não guarda a sua senha.** O aparelho recebe um token próprio, que você revoga em
  arborr.com.br/kindle a qualquer momento.
- **Não mexe na sua conta Amazon** nem abre livros com DRM (o KOReader não abre KFX/DRM).
- **Não exclui trilha nem pasta, nem edita texto.** Pelo Kindle dá para marcar status/checklist e
  excluir um tópico (com confirmação); o resto é só no Arborr web. É também o limite de um token
  roubado do aparelho.

## Limites conhecidos

- O primeiro envio depois de um tempo parado pode demorar alguns segundos (o servidor acorda).
- Dois aparelhos lendo o mesmo livro no mesmo dia: vale o maior tempo, não a soma.
- "Concluir tópico" respeita a ordem do checklist da trilha: se o livro não é o próximo item, o
  Arborr recusa e diz por quê.
- O token do aparelho fica no arquivo de configuração do KOReader (legível por USB). Perdeu o
  aparelho? Remova-o em arborr.com.br/kindle.
- **Excluir tópico não tem desfazer** (nem no Kindle, nem no web): por isso a confirmação mostra o
  nome do tópico.
- **Último a gravar vence.** Mexeu no mesmo tópico no Kindle sem Wi-Fi e no web, a ação do Kindle
  chega depois e vale — a não ser que o Arborr a recuse (trava ou ordem do checklist mudou): aí ela
  sai da fila, o motivo aparece e a trilha é baixada de novo.
- **O web não atualiza em tempo real**: as mudanças do Kindle aparecem quando você volta para a aba
  do Arborr (ou abre a página).
- **Trilha nunca aberta no Kindle não lê sem rede**: o cache é das trilhas que você abriu. As
  recomendações "Estudar agora" são da última vez que o Início atualizou com Wi-Fi.
- **Markdown formatado precisa do KOReader 2026.07+**; antes disso, o conteúdo aparece como texto.
  Imagens e tabelas do markdown não são desenhadas.
- **Sem leitor de tela**: o KOReader não tem um, e o VoiceView do Kindle só funciona nas telas da
  Amazon. O plugin compensa no que dá: estado sempre por extenso, alvos de toque grandes, navegação
  por teclas (Kindle 4, Oasis, Voyage) e o tamanho de letra que você escolheu.
