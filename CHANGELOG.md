# Histórico de mudanças

As mudanças de cada dia de trabalho, da mais recente para a mais antiga. As notícias para jogadores também aparecem no [site](https://tibia74.tech/).

## Em desenvolvimento (ainda não no servidor oficial)

### 2026-12-07 (release local-test-v3, cliente v117)

- **Biblioteca da Edron Academy:** 13 livros originais da 7.7 (Puldrak's wisdom, livros do Muriel, Heresies of the new age e outros) voltaram às estantes.
- **Invasões só com 10 jogadores online:** as invasões (raids) automáticas só começam com pelo menos 10 jogadores conectados. Com menos gente, a invasão marcada espera e tenta de novo dentro da janela dela. O comando `/raid` da equipe continua funcionando a qualquer hora.
- **Correção: chão preto com /ghost:** atravessando parede em /ghost, o cliente andava antes da resposta do servidor; quando o servidor recusava o passo, o mapa do cliente desalinhava e apareciam faixas de chão preto (relato do Discord, no depot de Thais). Agora, ao atravessar um tile não andável em /ghost, o cliente espera o servidor.
- **Pacote local atualiza o cliente:** o `Tibia74-Local.exe` guarda o SHA-256 do cliente instalado e baixa o cliente de novo quando sai uma release nova. Antes ele baixava uma vez só e quem tinha a local-test-v2 ficava com o cliente antigo para sempre (sem os bonecos do Tournament Camp e sem as sprites novas dos quadros, que apareciam invisíveis).
- **Cliente do pacote local completo:** o pacote do cliente leva o `Antigas_window.exe` (ajudante da tela cheia sem borda) junto com o `Antigas_gl.exe`.
- **Tela cheia ao abrir:** o cliente sempre abre em tela cheia sem borda. Ctrl+F ou o botão do meio passam para o modo janela só até fechar o jogo (antes a escolha ficava salva e o jogo voltava a abrir com a borda do Windows).

## No servidor oficial

### 2026-12-04

- **Correções da varredura nos scripts antigos:** a runa Animate Dead e a magia Undead Legion não respeitavam o limite de 2 summons do utevo res (dava para juntar dezenas de esqueletos), e o Undead Legion transformava corpo de jogador morto em esqueleto, apagando o loot junto; agora as duas param em 2 summons e corpo de jogador fica intacto. A corda puxava quem estava embaixo do buraco para o piso da frente sem conferir nada (monstro para dentro da PZ, jogador para dentro de casa alheia, em cima de outro jogador ou com PZ lock para dentro da PZ); agora só puxa se o piso aceitar a criatura. O Bestiary e a conquista de monstros mortos contavam summons de monstros (os fire elementals de um demon eram fonte infinita para o bônus permanente de XP); agora não contam, como no mural de tasks. O Eremo e a Angelina teleportavam quem estava com PZ lock (fuga depois de atacar ou matar); agora recusam como os barqueiros. A runa Disintegrate apagava itens dentro de casas; agora não funciona em tile de casa. A mensagem do primeiro login ainda falava "Das Antigas" em português; agora é "Welcome to Antigas 7.4!".
- **Correções da segunda varredura do dia:** o comando /globalboost passou a funcionar de verdade (exp, skill e magic level, com prazo, e continua depois de um restart). As alavancas que recolocam pedra, cerca, parede ou forno agora tiram antes quem está no tile, em vez de prender o jogador dentro do obstáculo. Os comandos de GM /looktype, /pos, /storagevalue e /addskill recusam valores inválidos e o /unmute tira também o mute do canal Help. A migração das conclusões antigas do bestiary passou a rodar. O Captain Fearless não cobra mais a viagem que às vezes ia para um navio fantasma inexistente, o Captain Sinbeard desembarca no cais em vez do mastro e a giant spider invoca poison spiders de novo. A magia Enchant Staff (exeta vis) voltou a funcionar, conjurar runas deixou de vazar memória e um monstro que pisava no teleporte de 32107,31566,9 não gera mais erro. As casas de Port Hope, que não têm acesso, saíram da janela de casas, e o save das casas ficou cerca de 3 vezes mais rápido.
- **Limpeza de arquivos e funções sem uso:** saíram o movement da orichalcum pearl, as rotas dos capitães para um destino que não existe, a janela modal antiga, falas de NPC de ofertas já retiradas, 66 funções e constantes antigas de compatibilidade, 6 monstros que não aparecem no mundo (frost dragon, crystal spider, wailing widow, dromedary, yellow butterfly e uma cópia do poison spider), os scripts de eventos desligados e ofertas do Rashid com itens inexistentes.

### 2026-12-03

- **Quadro de recompensas diárias nos depots:** ao lado do mural de tasks, cada depot ganhou um quadro de recompensas (Use no quadro). Todo dia ele tem três selos: **bronze** por ir até o quadro, **prata** por ganhar experiência caçando (2.000, 20.000, 60.000 ou 150.000, conforme a faixa de level) e **ouro** por terminar uma task do mural. Cada selo paga na hora, no próprio quadro: ouro e cogumelos, mana fluids e platinum, runa de ultimate healing e platinum, em quantidade maior nas faixas altas. O que não couber na mochila vai para o depot. Dia com os três selos conta para o **baú da semana**: no sétimo dia (não precisa ser seguido) ele abre com platinum e um anel ou amuleto. O dia vira no server save, junto com o mural. O quadro solta um brilho verde só para quem tem selo para pegar.
- **Sprites próprias para os dois quadros:** o mural de tasks deixou de usar o quadro negro comum do jogo e ganhou um quadro de cortiça com três cartazes; o quadro de recompensas é de tábuas escuras com três medalhas. Os dois foram desenhados por `tools/generate-wall-boards.py` seguindo a regra dos quadros de parede do 7.4 (desenho inclinado em 45 graus, 2x1 tiles em parede norte e 1x2 em parede oeste) e entram no `Tibia.dat`/`Tibia.spr` do cliente como itens novos.
- **Quadros usados a até 3 tiles:** o mural de tasks e o quadro de recompensas abrem com Use de até 3 tiles de distância, sem precisar encostar na parede. Em Thais o mural fica atrás do balcão do Benjamin e não dava para chegar nele.
- **Tela de personagem Night Watch:** a tela de escolha de personagem mostra a cidade inteira em volta do templo no tamanho do jogo, sem zoom. O personagem fica parado no templo onde está salvo e só olha em volta; não sai mais andando ao entrar. A tela segue a hora do jogo: de noite a cidade escurece e o personagem fica num círculo de luz, com tons de amanhecer e entardecer. Nome grande direto sobre o cenário, retrato redondo, relógio do jogo no canto e setas (ou as setas do teclado) para trocar de personagem. Ao clicar em Enter Game a luz fecha em volta dele e ele entra no jogo com o efeito de teleporte.
- **Mural de tasks nos depots:** cada depot ganhou um mural (Use no quadro). Ele sorteia 3 tasks de caça para a faixa de level do personagem (até 19, 20 a 39, 40 a 69 e 70 em diante) e o jogador escolhe uma. O progresso aparece na tela a cada kill e o prêmio cai no último kill: ouro direto no banco e experiência. Terminou, o mural sorteia mais 3. São até 3 tasks por dia e a terceira dá um anel ou amuleto de bônus. Largar a task não troca o sorteio.
- **Aba Bounty Hunter no mural:** os cartazes dos PKs procurados, com outfit, level e o ouro pela cabeça de cada um, e a recompensa que está na sua própria cabeça.
- **Brilho no mural de tasks:** o quadro de tasks de cada depot solta um brilho azul a cada 3 segundos, para o jogador saber qual quadro é o das tasks.
- **Correção: erro ao passar o mouse nos itens:** passar o mouse num item do inventário ou de uma mochila gerava um erro no cliente e o destaque do slot ao arrastar um item não aparecia.
- **Tournament Camp (área de treino):** acampamento a oeste da estrada do portão norte de Thais, com três alvos de arco, dois bonecos de treino, esteiras de palha e o NPC Herald. Online, os bonecos só medem o dano: a janelinha **Damage test** mostra o último golpe, a média, o maior e o dano por minuto, sem dar skill. A skill sobe **offline**: usar uma esteira abre a escolha (sword, axe, club, distance ou magic level) e **Log out and train** desloga ali mesmo; enquanto o personagem está fora, a skill escolhida e shielding sobem a 50% do ritmo normal. O tempo sai da reserva de descanso, de até 12 h, que enche jogando (1 h a cada 2 h online; todo personagem começa com 2 h). Ao voltar, o **Training Report** mostra o tempo treinado e o quanto cada barra andou. Os bonecos são sprites novos do cliente, montados com peças do próprio jogo por `tools/generate-training-dummies.py`.
- **Cliente sem a barra do Windows:** o jogo abre em tela cheia sem borda (do tamanho do monitor, sem trocar a resolução). Três botõezinhos discretos no canto do mapa (e no canto da tela de login) minimizam, alternam entre tela cheia e janela e fecham o jogo, e continuam lá no modo janela; Ctrl+F também alterna. Corrige também a tela cheia que ficava sempre por cima: com Alt+Tab, tecla Windows ou clique em outro programa o jogo agora minimiza, como os outros jogos. Quem faz isso é o `Antigas_window.exe`, um ajudante pequeno que o cliente abre sozinho.
- **Plaquinha de sinal no lugar do FPS e ping:** o texto "FPS / Ping" do canto do mapa virou uma plaquinha pedra e ouro com 4 barras de sinal. As barras e o ping ficam verdes abaixo de 100 ms, amarelos até 199 ms e vermelhos a partir de 200 ms; o FPS fica ao lado e fica vermelho abaixo de 30. As opções Show FPS / Show ping continuam valendo.
- **Correção: caixas quebradas apagavam o conteúdo:** quebrar caixa, baú, barril ou gaveta com machado, crowbar ou outra arma apagava tudo o que estava dentro. Agora o conteúdo cai no chão. Caixa na mochila ou no depot não quebra mais, nem objeto de quest (com actionid).
- **Correção: fugir de barco com PZ lock:** 21 capitães e barqueiros levavam quem tinha acabado de atacar ou matar. Agora eles recusam como no original ("First get rid of those blood stains!") até o PZ lock acabar.
- **Correção: Enchant Staff:** a magia saía sem exigir magic level 22 e premium. Agora exige os dois.
- **Casas pelo clique direito:** `!buyhouse` e `!leavehouse` saíram. Clicar com o botão direito na porta de uma casa livre mostra **Buy house**, com uma janelinha de preço, aluguel por semana, tamanho e camas; na sua casa aparece **Leave house**. Paga com o dinheiro da mochila e depois do banco, e salva o personagem e a casa na hora (uma queda do servidor não devolve mais o dinheiro nem a casa).
- **Janela de casas:** botão Houses no topo (ou **Show house** na porta) abre o minimapa da cidade com uma casinha em cada casa: verde livre, vermelha com dono, dourada a sua. Ao lado, a fachada da casa escolhida, dono, preço, aluguel, tamanho, camas, marcação no minimapa e uma lista ordenável por nome, tamanho ou preço.
- **Janela Info no lugar dos comandos "!":** botão Info no topo com a hora do jogo e a noite de caça, uptime, rates, frags (hoje, semana, mês), bounties, cansaço por criatura e a opção de magias como emote. Saíram `!time`, `!uptime`, `!serverinfo`, `!frags`, `!bounty`, `!fatigue`, `!spells`, `!deathlist`, `!pz` e `!share`: as mortes de um jogador ficam em **Deaths** no clique direito dele, os segundos do PZ lock no ícone de PZ e o shared experience no menu do próprio personagem, que agora avisa quando você está em luta.
- **Anti-bot em janela:** a pergunta anti-bot abre uma janelinha com a conta, um campo para a resposta e o tempo restante, em vez de pedir `!human` no chat.
- **Correção: casas de Port Hope:** as 45 casas estavam ligadas a uma cidade que não existe (9 em vez de 13): o aluguel não era cobrado e os itens de quem saísse iriam para um depot inexistente.
- **Correções de exploits dos sistemas novos:** monstro que levou golpe de um guarda da cidade não deixa loot nem conta para task, mesmo que o jogador tenha dado a maior parte do dano (antes bastava passar de 50% para usar os guardas de ajudantes). Summons de monstros (como os fire elementals de um demon) não contam para task. A esteira do Tournament Camp não serve mais para fugir de PK: com um jogador atacando ou dano de jogador no último minuto, o treino offline é recusado. As peças do camp (o cocho era empurrável) não se movem nem quebram. A lista de casas só é reenviada a cada 10 s por personagem.
- **Correções da varredura com vários jogadores:** a janela **Damage test** do Tournament Camp parava de mostrar os golpes de quem se afastava do boneco e voltava (só voltava a mostrar depois de passar do dano antigo); agora mostra cada golpe. A mensagem do bônus diário do mural usa o artigo certo ("an axe ring"). A lista de PKs procurados da aba Bounty Hunter e da janela Info é lida do banco no máximo a cada 30 s e serve todos os jogadores, em vez de uma consulta a cada pedido.
- **Correções da quarta varredura (quadros dos depots):** o anel ou amuleto do bônus da terceira task e do baú da semana ia direto para o dedo ou o pescoço de quem estava com o slot vazio e começava a gastar sem o jogador perceber; agora vai para dentro da mochila (ou de uma bag dentro dela) e, sem espaço, para o depot. Task terminada entre 06:00 e o server save das 06:05 contava para o dia anterior: avisava "Gold seal ready" sem liberar o selo de ouro e não entrava nas 3 tasks do dia novo; agora vale para o dia em que é paga. Clicar rápido nos três selos (ou pegar uma task e abrir a aba Bounty Hunter em seguida) fazia o servidor ignorar o segundo clique; agora ele responde alguns pedidos por segundo e só descarta enxurrada. A janela de recompensas aberta atualiza na hora em que o selo de prata ou de ouro fica pronto. A placa do quadro de recompensas de Ab'Dendriel mudou para o outro lado do mural de tasks, porque onde estava fechava uma das entradas do depot.
- **Quadros dos depots fora do balcão:** o mural de tasks de Thais e o de Carlin ficavam atrás do atendente, e o quadro de recompensas de Carlin, Kazordoon, Edron, Darashia e do segundo depot de Venore ficava atrás do balcão, em cima do correio ou dentro de um box de locker. Todos foram para uma parede livre do salão, com chão livre na frente. O quadro-negro que o mapa tinha atrás do Benjamin e da Liane saiu, para ninguém confundir com o mural.
- **Bordas nas raias do Tournament Camp:** as três raias de areia dos alvos de arco ganharam a borda de grama que as estradas do mapa têm (antes eram quadrados secos em cima da grama).

### 2026-12-02

- **Compras do NPC direto na mochila:** o que se compra vai para dentro das mochilas, inclusive bags dentro da backpack, e completa os montes que já existem (flechas, por exemplo). O que não couber vem empacotado em backpacks novas, uma dentro da outra, a 20 gp cada: 100 mana fluids chegam em 5 backpacks. Nada cai mais no chão. Sem espaço nenhum ou sem peso livre, o NPC recusa e não cobra; sem dinheiro para as backpacks, ele entrega o que cabe e devolve o ouro do resto. O troco também usa todas as mochilas e não cai mais no chão quando se paga com uma moeda grande e a mochila está cheia. Ouro que não cabe em lugar nenhum vai para o banco do personagem, com aviso, em vez de cair no chão.
- **Correção: ouro duplicado na compra de parcels:** comprar parcels (parcel + label) sem espaço ou sem peso livre devolvia o preço duas vezes, uma para o parcel e outra para o label. Agora cada item da compra devolve só a sua parte do preço, nunca mais do que foi pago, e a recusa por peso confere o item que o NPC entrega de verdade. Troco e compras também não entram mais dentro de parcels carregados na mochila (iriam junto pelo correio).
- **Itens em items.otb + items.xml:** o `items.srv` foi trocado pelo formato padrão do OpenTibia, que o Remere's Map Editor, o ItemEditor e o OTClient abrem direto. Os 5.275 itens mantêm os mesmos ids e atributos, conferidos campo por campo com o carregador antigo. Ver [docs/items.md](docs/items.md).

### 2026-11-27

- **Launcher novo com Guardian:** o launcher ganhou a tela nova (muralha com tochas, notícias do site e jogadores online) e o Guardian. Antes de abrir o jogo, ele confere cada arquivo do cliente com a lista assinada da versão, procura bots conhecidos abertos no computador e pede ao servidor um token para a sessão, que o cliente apresenta ao entrar. O que o launcher informa soma pontos no detector de bots do servidor. Continua sem punição automática: só a equipe é avisada.
- **Achievements como Trophy Hall:** a janela de Achievements virou uma sala do jogo com 12 pedestais, um por trilha (passos, level, monstros, PvP, mortes e as 7 skills). O item em cima de cada pedestal melhora a cada objetivo cumprido, a sala acende conforme o progresso e os troféus da parede do fundo são os 6 ranks. Clicar num pedestal mostra os 5 objetivos da trilha. As metas de level e de skill, que estavam sem prêmio e não contavam, voltaram a contar para o rank.
- **Trade no balcão do NPC:** a janela de trade virou uma lojinha do jogo. O NPC aparece atrás do balcão e fala o preço como no diálogo do 7.4, o item escolhido e as moedas ficam em cima do balcão, e os itens à venda aparecem em slots de mochila com o preço embaixo (o nome aparece ao passar o mouse). A quantidade é escolhida na barra de rolagem.
- **Raridade com aura de fundo:** o slot de um item com raridade acende por trás do sprite na cor do nível, com borda fina e um entalhe por nível na borda de baixo; lendário e mítico pulsam devagar. O raio sobre o item saiu do slot e do chão, onde entrou um halo suave. O tooltip mostra o nome do nível na cor dele.
- **Tela de personagem nova:** depois do login, o personagem escolhido aparece em destaque no templo da cidade dele, com o cenário do próprio jogo ao fundo, e a lista mostra outfit, level e vocação de cada personagem. O servidor passa a mandar esses dados na lista de personagens para o cliente novo; clientes antigos continuam funcionando.
- **Transições entre as telas:** o cliente abre saindo do preto, e login, tela de personagem e saída do jogo trocam com um fade em vez de um corte seco. Ao entrar no jogo a tela de personagem não corta: os botões somem, a placa com o nome vira uma barra de progresso, o personagem sai andando do templo da cidade dele enquanto anoitece em volta de uma luz de tocha e, quando o mapa está pronto, ele teleporta e o jogo se abre num círculo a partir dele (Esc cancela enquanto conecta).
- **NPCs falam sozinhos:** quando há jogador por perto e ninguém está conversando com eles, os NPCs soltam de tempos em tempos um rumor, uma dica de quest ou um comentário sobre o trabalho, em amarelo no mapa (cerca de 1.000 falas em inglês, algumas só de noite). Monstros continuam em laranja.
- **Luzes das cidades à noite:** postes, lampiões de parede e tochas fixas perto dos templos acendem sozinhos às 17:30 do jogo e só apagam às 07:00; à noite ninguém consegue apagá-los (a equipe pode). De dia voltam ao estado original do mapa.
- **Inspect bot para a equipe:** no menu do botão direito sobre um jogador, GM e GOD têm "Inspect bot" (janela com a chance de bot, sinais e detalhes do detector) e "Start bot check".
- **Noite de caça:** das 19:00 às 05:00 do jogo, os monstros dão 25% a mais de XP e de loot, nascem 25% mais rápido e batem 10% mais forte. O servidor avisa no começo e no fim da noite.
- **Cansaço por criatura:** caçar sempre o mesmo monstro reduz a XP dele aos poucos (até -40%), e o cansaço passa sozinho com o tempo. `!fatigue` mostra o cansaço atual.
- **Preço dinâmico nos NPCs:** quanto mais um item é vendido aos NPCs no servidor, menos eles pagam por ele (até a metade do preço), e o preço volta ao normal com o tempo. A taxa de ouro dos monstros voltou para 1x.
- **Recompensa por PK:** quem mata sem justificativa paga 100 gp por level, e o valor vira recompensa para quem matar o assassino. `!bounty` mostra os 10 maiores.
- **Aluguel semanal:** as casas cobram o aluguel toda semana; depois de 7 avisos sem pagamento, a casa é perdida e os itens vão para o depot.
- **Respawn pelo número de jogadores:** com poucos jogadores online os monstros nascem no tempo normal, e com mais gente o respawn fica mais rápido.
- **Correções do teste com bots:** pagar o aluguel zera os avisos, quedas do servidor não contam como aviso extra, a recompensa do bounty é salva na hora e os descontos de cansaço e de preço arredondam certo.
- **Removidos:** o Bosstiary da Game Wiki e o sistema de água (beber água não dá mais mana e a linha Water saiu da janela Skills). Beber da garrafa continua como no 7.4 original.
- **Ping:** o próximo passo sai assim que o servidor confirma o anterior, o que deixa a andada mais contínua com ping alto. O servidor desliga o atraso de agrupamento de pacotes (TCP_NODELAY) em cada conexão.

### 2026-11-26

- **Estabilidade:** limite de 100 níveis para bolsas dentro de bolsas, pedidos do Bestiary com limite de profundidade e de frequência, e proteções em troca de itens, zona de criatura e transformação de itens.
- **Denúncias (Ctrl+R):** só a staff fecha a denúncia de outro jogador, e a denúncia de quem sai do jogo é cancelada.
- **`!frags`:** as contagens da semana e do mês agora aparecem certas.
- **Cliente:** fechar um canal de chat não gera mais erro, e a descrição de itens com cargas não repete o ponto final.
- **Save automático:** todos os jogadores e casas são salvos a cada 5 minutos, em partes pequenas a cada 10 segundos para não travar o servidor. O personagem também é salvo ao fechar uma troca e ao mandar um parcel, o que evita itens clonados se o servidor cair.
- **Mailbox:** parcel ou carta sem etiqueta válida (personagem e cidade que existem) não é aceito e fica com quem tentou mandar.
- **Conexões:** quando faltam arquivos abertos no servidor (muitas conexões ao mesmo tempo), a porta continua aceitando logins em vez de fechar por 15 segundos.
- **Tela larga:** ao entrar no jogo, o mapa já aparece na largura certa, sem a piscada da visão clássica 15x11.
- **Dia e noite:** um dia do jogo dura 4 horas reais, com 2 horas de dia e 2 de noite, e o céu clareia e escurece aos poucos no amanhecer e no entardecer. `!time` mostra a hora do jogo.
- **Servidor local:** o `compose.yaml` reinicia o servidor sozinho depois do server save.

### 2026-11-25

- **Baús de exploração:** um baú escondido em cada região (Thais, Carlin, Kazordoon, Ab'Dendriel, Edron, Darashia, Venore, Ankrahmun, Rookgaard e Port Hope). Quem encontra escolhe um bônus permanente para o personagem: ouro, mana ou vida.
- **Barras de skill** mais discretas na janela Skills, sem o contorno preto.
- **Regeneração na janela Skills:** mostra quanto de vida e mana o personagem recupera e de onde vem (comida e baús de exploração).
- **Luz clássica:** a iluminação fica sempre ligada, como no 7.4, e as tochas duram o dobro.
- **F1 para a equipe:** lista dos comandos de GM, montada pelo servidor a partir das talkactions.
- **Detecção de bots:** o servidor identifica comportamento automatizado e avisa a equipe.
- **Estabilidade:** correções de travamentos e abusos conhecidos do TFS e do OTClient, como containers acima da capacidade, criaturas removidas durante o combate e texto anônimo nos canais públicos.
- **Organização do repositório:** scripts próprios do projeto em pastas `custom/`; cliente, launcher e site na raiz (`client/`, `launcher/`, `site/`); infraestrutura em `infra/`; testes separados por linguagem em `tests/`.

### 2026-11-24

- **Trade avisa antes de faltar espaço:** a janela mostra a capacidade e avisa quando a compra não cabe no peso ou na mochila, ou quando o troco vai cair no chão.
- **Água e comida por até 1 hora,** com o tempo restante nas linhas Food e Water da janela Skills.
- **Bônus de XP e skills** de volta, junto com os bônus de achievements e Bestiary.
- **Game Wiki (em desenvolvimento):** livro no cliente com Bestiary, Itempedia, Hunting Guide e Bosstiary.
- **Labirinto e alavanca do mapa original** voltaram a funcionar como no 7.4.

### 2026-11-23 (launcher v78)

- Servidor público de volta, com banco novo: as contas antigas precisam ser criadas de novo.
- **Trade com NPCs:** diga `hi` e depois `trade` para abrir a janela de compra e venda.
- **Balão de conversa** sobre os NPCs; clique direito cumprimenta em vez de atacar. NPCs têm barra azul na lista de batalha.
- **Mapa original do 7.4:** trainers, Yalahar, ilhas extras, arena e cavalos foram retirados.
- **Minimapa completo** com marcações de templos, bancos, lojas, quests e escadas.
- **Cliente só OpenGL e wide screen,** com andar mais fluido em ping alto e botão do Discord.

### 2026-10-23

- Pacote localhost para Windows: servidor, banco de teste e cliente em um só download, abertos pelo `Tibia74-Local.exe`.

### 2026-10-22

- Novo nome do projeto e repositório público, com os avisos de autoria e licença das bases preservados.
