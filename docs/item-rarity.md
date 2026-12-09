# Raridade de equipamentos

## Regras

A raridade dá bônus pequenos ao personagem (09/12/2026). Cada status vale conforme o tier: vida máxima, mana máxima e resistência de 1% a 5%; velocidade de +1 a +5 fixos; skills, ataque e defesa de +1 a +3 (metade do tier, arredondada para cima). Somando todo o equipamento, o personagem tem no máximo +10% de vida, +10% de mana, 10% de resistência por elemento, +10 de velocidade e +3 em cada skill. Magic level nunca vem da raridade: não é mais sorteado, e itens antigos com ele não aplicam nem mostram esse status. Um item só dá bônus no próprio slot (arma e escudo nas mãos, o resto onde é vestido); segurado na mão ou no slot de flecha, não dá nada.

Cada equipamento elegível criado pelo loot de monstros pode receber uma raridade. A quantidade de status por item corresponde ao tier: incomum 1, raro 2, épico 3, lendário 4 e mítico 5. Cada item recebe status distintos, sem repetição no mesmo item. A configuração `itemRarityLootChance` usa escala de 0 a 10000; o padrão 1000 representa 10% dos equipamentos elegíveis. As chances originais de cada item no loot continuam valendo.

| Raridade | Identidade visual | Peso entre os itens com raridade | Status por item |
|---|---|---:|---:|
| Incomum | Jade; 1 marca | 50% | 1 |
| Raro | Azul aço; 2 marcas | 27% | 2 |
| Épico | Lavanda; 3 marcas | 14% | 3 |
| Lendário | Ouro antigo; 4 marcas | 7% | 4 |
| Mítico | Carmim; 5 marcas | 2% | 5 |

- A primeira linha preserva o status principal do tipo do equipamento: armas recebem ataque, escudos defesa, botas velocidade, joias uma skill, e torso/pernas vida, mana ou resistência.
- Os status adicionais são sorteados sem repetição entre vida máxima, mana máxima, velocidade, resistências (físico, energia, terra, fogo e gelo) e skills (fist, club, sword, axe, distance, shielding, fishing e magic level). Magic level saiu do sorteio.
- O valor gravado no item continua o antigo; o que vale no jogo e aparece no look é o valor aplicado acima, calculado pelo tier (`Item::getRarityAppliedValue`).
- Ataque e defesa somam o bônus ao atributo nativo ou refinado do item; varinhas somam o bônus ao dano.
- Capacetes, mochilas, munição e outros itens empilháveis ficam fora do sorteio.

Equipar, retirar ou transformar um item raro recalcula os bônus uma vez; subir ou perder nível recalcula os percentuais de vida e mana. Efeitos nativos, como a skill de um anel equipado, continuam sendo aplicados e removidos normalmente, uma única vez.

## Identificação no cliente

O módulo `game_rarityvisuals` identifica os tiers por cores e marcas nos slots do inventário e dos containers, além de efeitos nos itens no chão. Tooltips apresentam os atributos completos. Os efeitos visuais não alteram as chances ou os atributos dos itens.

Corpos ainda não abertos recebem uma indicação visual até o servidor confirmar a abertura. Essa indicação não representa a quantidade de itens restantes no corpo.

## Persistência e integração

A raridade pertence à instância do item. O atributo 39 guarda o tier e o status principal; o atributo 40 guarda os status adicionais em códigos compactos de cinco bits. Clones, salvamentos e transformações preservam ambos. Equipamentos salvos no formato antigo recebem status faltantes de forma determinística ao carregar, então o próximo salvamento os persiste sem mudar o tier ou o primeiro status. Nenhum bônus de raridade é gravado nos atributos base do personagem.

O opcode 127 envia tier e todos os status ao cliente. Atualizações de slots do inventário levam os metadados no mesmo pacote do item para evitar um quadro sem cor no login; containers continuam recebendo metadados junto com seu conteúdo. Consultas para páginas e mudanças individuais continuam usando tokens, e respostas antigas são descartadas. Tooltips listam os status completos; bordas e cores são restauradas após arrastar e limpas quando o item muda.

O Market atual representa ofertas por tipo/quantidade e não suporta atributos da instância; portanto recusa itens raros e refinados. Vendas a NPCs também protegem raros contra consumo por ID. Entregas de quests mantêm a regra original de aceitação de itens.

## Testes reproduzíveis

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DTFS_BUILD_RARITY_TESTS=ON
cmake --build build --parallel 1
ctest --test-dir build --output-on-failure
```

O teste C++ usa o núcleo real, `items.otb`/`items.xml`, vocações e uma definição de NPC; não inicia mundo, banco ou listeners. Abrange atributos persistidos, refino, ausência de efeitos numéricos da raridade sobre dano/resistência/evolução, chamadas Lua, loot e os caminhos de equipar/retirar/transformar anéis com efeitos nativos.

As suítes [`rarity-ui-tests.lua`](../tests/lua/rarity-ui-tests.lua) e [`rarity-economy-tests.lua`](../tests/lua/rarity-economy-tests.lua) exercitam os scripts com objetos simulados.

## Compatibilidade dos dados

Itens raros persistem os atributos 39 e 40. Uma versão do servidor que não conheça esses atributos pode perder os metadados ao carregar ou salvar itens. Mudanças no formato precisam preservar os dois atributos. Definir `itemRarityLootChance = 0` suspende novos sorteios e mantém a raridade dos itens existentes.
