**Português (Brasil)** | [English](README.en.md)

# Rolê

Todos os eventos da sua cidade num app só, sem conta. Shows, stand-up, teatro, circo, festas, futebol e as
sessões de cinema, juntados dos sites de ingresso pelo próprio celular. Funciona em qualquer cidade do Brasil.

<table align="center">
  <tr>
    <td align="center" valign="top"><img src="docs/screenshots/inicio.png" width="230"><br><sub><b>Início</b></sub></td>
    <td align="center" valign="top"><img src="docs/screenshots/cinema.png" width="230"><br><sub><b>Cinema</b></sub></td>
    <td align="center" valign="top"><img src="docs/screenshots/filme.png" width="230"><br><sub><b>Sessões do filme</b></sub></td>
  </tr>
  <tr>
    <td align="center" valign="top"><img src="docs/screenshots/mapa.png" width="230"><br><sub><b>Mapa</b></sub></td>
    <td align="center" valign="top"><img src="docs/screenshots/salvos.png" width="230"><br><sub><b>Salvos</b></sub></td>
    <td align="center" valign="top"><img src="docs/screenshots/cidade.png" width="230"><br><sub><b>Qualquer cidade</b></sub></td>
  </tr>
</table>

## O que tem

- **Início:** cards com imagem, data, local e preço, do mais próximo no tempo ao mais distante. Dá para ordenar
  por menor preço ou pelo mais perto de você (se liberar a localização).
- **Filtros:** só famosos, PCD, idoso, meia-entrada, ingresso solidário (quilo de alimento) e por tipo: shows,
  comédia, teatro, futebol, circo, infantil, festas.
- **Cidade:** qualquer um dos 5.570 municípios; toque no nome da cidade no topo (ou em Ajustes) para buscar outra
  ou pegar a mais perto de você.
- **Só famosos:** cada artista é comparado com os do seu gênero (rock com rock, pagode com pagode, humor com humor),
  pelos fãs no Deezer e pela procura na Wikipédia, e quem é do estado da cidade escolhida entra com bem menos.
  Jogos dos grandes clubes e das séries nacionais sempre contam.
- **Detalhe:** descrição, preço por setor (inteira e meia), idoso, solidário, PCD, show de abertura, mapa e o
  botão de comprar, que abre o site de venda. Se mais de um site vende, você escolhe qual.
- **Sem duplicados:** o mesmo show em dois sites vira um card só, com os dois sites para comprar.
- **Cinema:** os filmes em cartaz na cidade (Ingresso.com) e, em cada um, as sessões por dia e por cinema,
  dublado ou legendado, 3D, preço; tocar no horário abre a compra. Sessões que já começaram não aparecem.
- **Mapa:** um pin por local; locais muito juntos viram uma bolinha com o total, que aproxima ao tocar. Tocando no
  pin, aparecem os eventos de lá. Abre na cidade, ou
  na sua casa se a localização estiver liberada. Mapa do OpenStreetMap, sem chave.
- **Salvos:** toque no marcador de qualquer card para guardar o evento; ele fica lá até o dia do evento.
- **Ajustes:** tema claro, escuro ou do celular, e a localização liga e desliga quando quiser. No Android, dá para
  procurar e instalar a versão nova do app por ali.
- Eventos que já aconteceram somem sozinhos.

## Como funciona

Não tem servidor nem conta. Ao abrir, o app mostra na hora o que já tinha guardado e, por trás, lê os sites de
ingresso, junta os eventos e completa os detalhes. Tudo fica guardado no celular, então das próximas vezes só os
eventos novos custam alguma coisa. Ele relê os sites sozinho uma vez por dia, quando você abre o app; puxando a
lista para baixo, na hora. A localização e os eventos salvos nunca saem do aparelho.

Sites lidos hoje: Sympla (e Sympla Bileto), Uhuu, Clube do Ingresso, Ingresse, Ticketmaster, Fastix, Ticket360,
Bilheteria Digital, Ticket for Fun, os jogos de futebol na cidade (Brasileirão A, B e C, Copa do Brasil,
Libertadores, Sul-Americana e os estaduais que a ESPN publica: Gaúcho, Paulista, Carioca, Mineiro e a Copa do
Nordeste) e o cinema do Ingresso.com. Cada site é lido para a cidade escolhida; nas cidades menores alguns não têm
nada.

A lista de municípios vem de [kelvins/municipios-brasileiros](https://github.com/kelvins/municipios-brasileiros)
(MIT).

## Compilar

Flutter 3.50 ou mais novo.

```
cd app
flutter test
flutter build apk --release --split-per-abi   # Android
BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ipa   # iOS (precisa de um Mac); só usa a localização com o app aberto
```

Para conferir os sites de verdade (quantos eventos cada um dá, pedidos, erros e limites de taxa), rode
`LIVE=1 flutter test test/live_probe_test.dart` dentro de `app` (`CITY="Curitiba/PR"` para outra cidade). Leva uns
20 minutos: a primeira leitura completa faz cerca de 1.300 pedidos, devagar de propósito.

## Licença

MIT
