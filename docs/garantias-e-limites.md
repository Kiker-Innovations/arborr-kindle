# Arborr para Kindle — garantias e limites

O que o plugin nunca faz e os limites conhecidos. Instalação no [README](../README.md).

## O que ele nunca faz

- **Não liga o Wi-Fi sozinho.** Em segundo plano só envia se já houver rede (ao fechar o livro,
  suspender ou reconectar). As ações do menu pedem a rede como o resto do KOReader.
- **Não apaga no Arborr o que não foi apagado no Kindle.** Apagar um destaque no KOReader apaga
  ele no Arborr no próximo envio; destaques que vieram do My Clippings nunca são apagados pelo plugin.
- **Não guarda a sua senha.** O aparelho recebe um token próprio, que você revoga em
  arborr.com.br/kindle a qualquer momento.
- **Não mexe na sua conta Amazon** nem abre livros com DRM (o KOReader não abre KFX/DRM).

## Limites conhecidos

- O primeiro envio depois de um tempo parado pode demorar alguns segundos (o servidor acorda).
- Dois aparelhos lendo o mesmo livro no mesmo dia: vale o maior tempo, não a soma.
- "Concluir tópico" respeita a ordem do checklist da trilha: se o livro não é o próximo item, o
  Arborr recusa e diz por quê.
- O token do aparelho fica no arquivo de configuração do KOReader (legível por USB). Perdeu o
  aparelho? Remova-o em arborr.com.br/kindle.

