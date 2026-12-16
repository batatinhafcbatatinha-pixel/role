**Português (Brasil)** | [English](README.en.md)

# Rolê

Todos os eventos de Porto Alegre num app só, sem conta. Shows, stand-up, teatro, circo, festas e os jogos de
Grêmio e Inter, juntados dos sites de ingresso pelo próprio celular.

## O que tem

- **Início:** cards com imagem, data, local e preço, do mais próximo no tempo ao mais distante. Dá para ordenar
  por menor preço ou pelo mais perto de você (se liberar a localização).
- **Filtros:** só famosos, PCD, idoso, meia-entrada, ingresso solidário (quilo de alimento) e por tipo: shows,
  comédia, teatro, futebol, circo, infantil, festas.
- **Só famosos:** entra quem tem muitos fãs no Deezer, ou artigo na Wikipédia sobre a pessoa, banda ou clube com
  muitas notícias recentes, muitos leitores ou muitos seguidores nas redes. Jogos de Grêmio e Inter sempre contam.
- **Detalhe:** descrição, preço por setor (inteira e meia), idoso, solidário, PCD, show de abertura, mapa e o
  botão de comprar, que abre o site de venda. Se mais de um site vende, você escolhe qual.
- **Sem duplicados:** o mesmo show em dois sites vira um card só, com os dois sites para comprar.
- **Mapa:** um ponto por local com quantos eventos ele tem; tocando, aparecem os eventos de lá. Com a localização
  liberada, o mapa abre na sua casa.
- **Meus clicados:** os eventos em que você tocou em Comprar, até o dia do evento.
- **Ajustes:** tema claro, escuro ou do celular, e a localização liga e desliga quando quiser.
- Eventos que já aconteceram somem sozinhos.

## Como funciona

Não tem servidor nem conta. Ao abrir, o app mostra na hora o que já tinha guardado e, por trás, lê os sites de
ingresso, junta os eventos e completa os detalhes. Tudo fica guardado no celular, então das próximas vezes só os
eventos novos custam alguma coisa. A localização e os seus cliques nunca saem do aparelho.

Sites lidos hoje: Sympla (e Sympla Bileto), Uhuu, Clube do Ingresso, Ingresse, Ticketmaster, Fastix, Ticket360, Bilheteria Digital, Ticket for Fun e os jogos de futebol em Porto Alegre (Brasileirão, Gauchão,
Copa do Brasil, Libertadores e Sul-Americana). Por enquanto só Porto Alegre.

## Compilar

Flutter 3.50 ou mais novo.

```
cd app
flutter test
flutter build apk --release --split-per-abi   # Android
flutter build ipa                             # iOS (precisa de um Mac)
```

Para conferir os sites de verdade (quantos eventos cada um dá, pedidos, erros e limites de taxa), rode
`LIVE=1 flutter test test/live_probe_test.dart` dentro de `app`. Leva uns 20 minutos: a primeira leitura completa
faz cerca de 1.300 pedidos, devagar de propósito.

## Licença

MIT
