![Tibia 7.4 - A classic rpg version](docs/assets/tibia74-banner.png)

# Tibia 7.4 - A classic rpg version

[![Discord](https://img.shields.io/badge/Discord-join-5865F2?logo=discord&logoColor=white)](https://discord.gg/CVneyh53mZ)
[![Site](https://img.shields.io/badge/site-tibia74.tech-c8a040)](https://tibia74.tech/)
[![License](https://img.shields.io/badge/license-GPL--2.0-blue)](LICENSE)

An independent MMORPG server inspired by Tibia 7.4. This repository holds the C++ core, the Lua scripts, the project's client modules (OTClient, OpenGL only), the launcher, the website and a localhost environment for development and testing.

The server is called **Antigas**, the name you see in the launcher, in the client and on the in-game currency (Antigas Coins). *Tibia 7.4 - A classic rpg version* is the name of the project and of this repository.

**Official site:** [tibia74.tech](https://tibia74.tech/) · **Discord:** [discord.gg/CVneyh53mZ](https://discord.gg/CVneyh53mZ)

## Play now

The official server is online. Create an account on the [site](https://tibia74.tech/index.php?jogar=1#criar-conta), download the [launcher](https://tibia74.tech/index.php?jogar=1#download) and log in. The [player guide](https://tibia74.tech/wiki.php#guia) covers the first steps.

The launcher (current version: **v117**) downloads the client, checks the signatures and keeps everything up to date. It needs Windows and an OpenGL graphics card.

## What is different

**True to 7.4.** The goal is to get as close as possible to Tibia 7.4 as it was, in sprites, map and systems. The map is back to the original: areas that did not exist back then (Yalahar, trainers, arenas, extra islands and buildings) were removed. Most combat, defense, experience and progression formulas come from the 7.72 server code that circulates in the community, adapted to this core. Light is always the game's own light, with no option to brighten the screen. See the [damage and defense formulas](docs/combat-formulas.md) and the [known differences from 7.4](docs/classic-74-compatibility.md).

**Systems of its own.** The look is classic, but the server has systems that did not exist back then:

- **Task board and Bounty Hunter:** a board in every depot draws 3 hunting tasks for your level range; gold goes to the bank and the third task of the day gives a ring or amulet. The Bounty Hunter tab lists the wanted player killers and the gold on each head.
- **Daily rewards:** a second board in every depot with three seals a day (visit, hunt, finish a task). Seven days with all three seals open the weekly chest.
- **City guards:** guards attack monsters that are lured into town. A monster hit by a guard drops no loot and does not count for tasks.
- **Tournament Camp:** a camp north of Thais with archery targets, training dummies and straw mats. Dummies show a damage test window; a mat logs you out to train a skill offline.
- **Houses:** buy or leave a house with a right-click on its door. A Houses window shows the city map with every house, owner, price, weekly rent and beds, and the Game Wiki has a Houses tab.
- **Info window:** game time and hunting night, rates, frags, bounties and creature fatigue in one window, in place of the old `!` commands.
- **Night Watch character screen:** your character stands in the temple of its home town, under the light of the game clock.
- **Borderless client:** fullscreen without the Windows title bar, with three small buttons (minimize, window mode, exit) and a stone-and-gold plate for ping and FPS.
- **Trophy Hall:** achievements shown as a hall with 12 pedestals that improve with each goal, and the 6 ranks on the back wall.
- **Item rarity:** five tiers with extra attributes, a colored aura behind the slot and a halo on the ground, and a **Loot** channel colored by rarity.
- **NPC shop and speech:** a shop window behind the NPC's counter; what you buy goes straight into your backpacks, and NPCs talk on their own (rumors and quest hints).
- **Market, Bestiary and Game Wiki:** buy and sell offers in Gold and Antigas Coins, kill counters with experience bonus, and an in-client book with Bestiary, Itempedia, Hunting Guide and Houses.
- **Exploration chests** and a **quest journal.**

See the [systems guide](docs/systems.md) for the rules of each one. Use the client distributed by the project to stay compatible.

## Screenshots

Taken with the project's client on the test server (December 2026).

| | |
| --- | --- |
| ![Borderless client with the ping and FPS plate and the three window buttons](docs/screenshots/13-borderless-client.jpg) | ![Night Watch character screen in the temple of Thais](docs/screenshots/14-night-watch-character-screen.jpg) |
| ![Task board of Thais with three hunting tasks](docs/screenshots/16-task-board.jpg) | ![Bounty Hunter tab with the wanted player killers](docs/screenshots/17-bounty-hunter.jpg) |
| ![Daily rewards board with the bronze, silver and gold seals](docs/screenshots/18-daily-rewards.jpg) | ![City guard attacking an orc warrior at the north gate of Thais](docs/screenshots/15-city-guards.jpg) |
| ![Tournament Camp with training dummies and the offline training window](docs/screenshots/19-tournament-camp.jpg) | ![Trophy Hall of the achievements](docs/screenshots/02-trophy-hall.jpg) |

<details>
<summary>More screenshots</summary>

| | |
| --- | --- |
| ![Game Wiki: Houses tab with map, owner, price and rent](docs/screenshots/20-wiki-houses.jpg) | ![Houses window with every house of Thais on the map](docs/screenshots/21-houses-window.jpg) |
| ![Info window with game time, rates, frags, bounties and fatigue](docs/screenshots/22-info-window.jpg) | ![NPC shop: the purchase goes straight into the backpack](docs/screenshots/23-npc-shop-backpack.jpg) |
| ![Rarity aura in the inventory slots and halo on the ground](docs/screenshots/24-rarity-aura.gif) | ![NPCs talking on their own](docs/screenshots/25-npc-speech.gif) |
| ![Day and night with the city lights](docs/screenshots/26-day-night.gif) | ![Skills window with the skill bars](docs/screenshots/06-skill-bars.gif) |
| ![Widescreen hunt with the Loot channel colored by rarity](docs/screenshots/01-widescreen-hunt.jpg) | ![Market with buy and sell offers](docs/screenshots/05-market.jpg) |
| ![Game Wiki: Bestiary with kills, map locations and loot](docs/screenshots/10-wiki-bestiary.jpg) | ![Game Wiki: Hunting Guide filtered by vocation, level and solo or party](docs/screenshots/12-wiki-hunting-guide.jpg) |
| ![Game Wiki: Itempedia with attributes, droppers and NPCs](docs/screenshots/11-wiki-itempedia.jpg) | |

</details>

## What's new

The latest update brought:

- **Task board** and **daily rewards board** in every depot, with their own wall sprites, usable from up to 3 tiles away.
- **Bounty Hunter** tab with the wanted player killers.
- **Tournament Camp** with damage test and offline training.
- **City guards** that defend the towns from lured monsters.
- **Houses** by right-click on the door, the **Houses window** and the Houses tab in the Game Wiki.
- **Info window** in place of the `!` commands, and the anti-bot question in a small window.
- **Night Watch** character screen, **borderless fullscreen** client and the **ping and FPS plate.**
- **NPC purchases straight into the backpack:** what does not fit comes packed in new backpacks, and nothing drops on the floor.
- **Trophy Hall** achievements, **rarity aura**, **NPC speech**, **city lights** at night and the **hunting night** (more XP and loot, stronger monsters).

The full history is in the [CHANGELOG](CHANGELOG.md) (in Portuguese).

## Try it on your computer

Download the [local package for Windows](https://github.com/djowww/tibia-7.4-a-classic-rpg-version/releases/tag/local-test-v3), extract it and open **Tibia74-Local.exe**, with Docker Desktop installed. The package includes the client; when you use the repository instead, the starter downloads the client and checks it by SHA-256. The starter's code is in [`local/launcher/Tibia74Local.cs`](local/launcher/Tibia74Local.cs).

| Account | Password | Character |
| --- | --- | --- |
| `2` | `local123` | `Local Adventurer` |
| `1` | `1` | `Gamemaster on Antigas` (GOD, for testing) |

Server and client use **127.0.0.1**, ports **17173/17174**. Database and keys are prepared automatically, with no production data. The first start compiles the server and can take several minutes; it needs internet. Closing the game stops the local server without erasing progress.

See the [local environment guide](local/README.md) for requirements, persistence and troubleshooting. You do not need to set up the website or payments to play locally.

## For developers

### Repository layout

| Path | Contents |
| --- | --- |
| `src/` | C++ core: world, combat, network, persistence and Lua APIs. |
| `data/` | Lua scripts, NPCs, monsters, items, XML definitions and map. The project's own scripts live in the `custom/` subfolder of each type (for example `data/creaturescripts/scripts/custom/` and `data/lib/custom/`). |
| `data/sql/` | Market schema and migrations. |
| `client/` | Modules, layouts, images and styles of the project's client. Not a full OTClient distribution. |
| `launcher/` | Windows launcher (`AntigasLauncher`), the borderless window helper (`AntigasWindow`) and the client packaging script. |
| `site/` | Website PHP pages, translations and the public download manifest. |
| `local/` and `compose.yaml` | Localhost environment: empty database, test accounts and client starter. |
| `tests/` | Tests by language (`cpp/`, `lua/`, `python/`, `php/`, `launcher/`). |
| `tools/` | Generators (Game Wiki, minimap, quest catalog, client sprites and pictures), lint and release signing. |
| `docs/` | Build, systems and component guides, and the screenshots of this page. |
| `config.example.lua` | Configuration template for your own installation. |

The server uses MySQL/MariaDB. The local environment includes a demo database and Docker Compose setup; the full client is distributed in the local release. The private services of the portal and payments are not part of that environment. The production launcher checks ECDSA signatures and SHA-256. See [building and configuration](docs/building.md) and [client, launcher and website](docs/client-and-web.md).

### Build the server

On Linux, with CMake 3.16+, a C++11 compiler and the dependencies installed:

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
```

Dependencies include Boost System/Filesystem, LuaJIT, PugiXML, GMP and the MySQL/MariaDB client library. The [build guide](docs/building.md) lists the requirements and the configuration needed to run the server.

### Run the tests

From the repository root:

```sh
# Python: code, data, workflows and this README
PYTHONPATH=tests/python python3 -m unittest discover -s tests/python -p "test_*.py"

# Lua: server scripts and client modules
luajit tests/lua/achievements-tests.lua

# C++: enable the suites with the TFS_BUILD_*_TESTS CMake options
cmake -S . -B build -DTFS_BUILD_RARITY_TESTS=ON -DTFS_BUILD_CLASSIC_RULES_TESTS=ON
cmake --build build --parallel
ctest --test-dir build --output-on-failure
```

The [tests guide](tests/README.md) explains each folder.

## Contributing

Read the [contribution guide](CONTRIBUTING.md) to propose changes and the [security policy](SECURITY.md) to report vulnerabilities. To chat, ask questions or report bugs, join the [Discord](https://discord.gg/CVneyh53mZ) or open an [issue](https://github.com/djowww/tibia-7.4-a-classic-rpg-version/issues/new/choose). More documentation in [docs/INDEX.md](docs/INDEX.md). Most guides are in Portuguese.

## Credits and licenses

The maintenance and adaptations of this project keep the authorship of the bases it uses:

- **CipSoft and the creators of Tibia:** creators of the game and of the reference universe. This project is independent and has no official link with CipSoft.
- **Alejandro Mujica:** the core headers identify the base as **Tibia GIMUD Server**, copyright 2017, under GPL version 2 or later.
- **The OpenTibia and OTClient communities and the contributors of the distributions used:** bases, tools and knowledge. The client contains references to OTClientV8; each component's notices stay in its files.
- **rxi:** Lua JSON library, under the MIT license, with the original notices kept in the server and in the client.
- **Contributors and community:** contributions, tests and reports recorded in the [commit history](https://github.com/djowww/tibia-7.4-a-classic-rpg-version/commits/main/) and the [contributor list](https://github.com/djowww/tibia-7.4-a-classic-rpg-version/graphs/contributors).

The server code is distributed under the [GPL version 2 or later](LICENSE). See [NOTICE.md](NOTICE.md) and each file's header for origin and terms. These notices do not give a single license to maps, graphics, music or other third-party content. The banner and the screenshots use captures of the project's own client.
