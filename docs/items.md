# Itens: items.otb e items.xml

O servidor lê os itens de dois arquivos no formato padrão do OpenTibia, os mesmos que o Remere's Map Editor (RME), o ItemEditor e o OTClient entendem:

- `data/items/items.otb`: arquivo binário com o grupo de cada item (chão, recipiente, arma...), as flags de mapa (bloqueia passagem, bloqueia tiro, pode pegar, empilha, fica por cima, pendura na parede...), a velocidade do chão, a luz e a ordem de desenho. O id do servidor é igual ao id do cliente (o servidor recusa o arquivo se forem diferentes). Versão 3.3, a mesma registrada no cabeçalho do `map.otbm`.
- `data/items/items.xml`: nome, artigo, descrição e todos os atributos de jogo (peso, ataque, defesa, armadura, slot, capacidade, decaimento, campos de fogo/energia/veneno, bônus de skill, proteções, camas, disfarces...).

Até 02/12/2026 tudo ficava em `data/items/items.srv`. A troca manteve os 5.275 itens com os mesmos ids e atributos: o servidor novo carrega exatamente os mesmos valores, campo por campo, que o carregador antigo.

## Editar

- **Flags de mapa, grupo, luz e velocidade:** ItemEditor abrindo o `items.otb` (com o `Tibia.dat`/`Tibia.spr` do cliente 7.72).
- **Nome e atributos:** direto no `items.xml`. Cada atributo é um `<attribute key="..." value="..."/>` e vale na ordem em que aparece (`slottype` e as proteções `absorb*` se somam).
- **Mapa:** no RME, use o `items.otb` e o `items.xml` desta pasta na versão de cliente do mapa.

Item novo precisa entrar nos dois arquivos com o mesmo id. Sprite nova de verdade (que não existe no cliente 7.72) entra no fim do `Tibia.dat`; como os ids 5302 a 5364 do servidor já são de itens aposentados, o item do servidor ganha outro id e usa `disguise` + `disguisetarget` apontando para o id do cliente. É assim que `tools/generate/generate-wall-boards.py` cria o mural de tasks e o quadro de recompensas (servidor 5365 a 5368, cliente 5302 a 5305). Depois de mudar itens, rode `python3 tools/generate/generate-game-wiki.py` para atualizar a Game Wiki.

## Chaves do items.xml

| Chave | O que faz |
| --- | --- |
| `type` | `container`, `chest`, `key`, `door`, `teleport`, `bed`, `rune`, `depot`, `mailbox`, `magicfield` |
| `weight`, `containersize`, `duration`, `decayto`, `charges`, `rotateto` | peso (centésimos de oz), slots, tempo em segundos até decair, item em que decai, cargas, item ao girar |
| `attack`, `defense`, `armor`, `range`, `hitchance`, `maxhitchance` | combate |
| `weapontype`, `ammotype`, `missileeffect`, `slottype` | tipo de arma, munição, efeito do tiro, slot do corpo |
| `transformequipto`, `transformdeequipto`, `changetarget`, `destroytarget`, `disguisetarget` | trocas de id ao equipar, usar, destruir e o id mostrado ao cliente |
| `writeable`, `writeonceitemid`, `maxtextlen` | escrita |
| `speedboost`, `*boost`, `absorb*`, `healthgain`/`managain`/`*ticks`, `invisible`, `manashield`, `suppressdrunk` | efeitos de equipamento |
| `field` | campo mágico (`fire`, `energy`, `poison`) com `damage`, `ticks`, `count` e `start` dentro, na ordem |
| `useevent`, `collisionevent`, `separationevent`, `distuse`, `changeuse`, `disguise`, `corpse`, `destroy`, `showduration`, `stopduration`, `allowpickupable`, `replaceable` | comportamentos do 7.4 sem flag no OTB |
