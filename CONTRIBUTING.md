# Como contribuir

Tibia 7.4 - A classic rpg version reúne código C++, scripts Lua e componentes complementares do cliente e do portal. Comece pela [documentação](docs/INDEX.md) e pelo [guia de compilação](docs/building.md).

## Relatar um problema

Abra uma [issue](https://github.com/djowww/tibia-7.4-a-classic-rpg-version/issues) com o comportamento esperado, o que aconteceu, a versão ou commit utilizado e os passos para reproduzir. Inclua apenas o trecho de log necessário.

Para vulnerabilidades, use o canal indicado em [SECURITY.md](SECURITY.md).

## Propor uma mudança

1. Crie uma branch a partir da `main` atual.
2. Mantenha o pull request focado em uma mudança e explique o problema que ela resolve.
3. Preserve os avisos de autoria e licença dos arquivos.
4. Atualize a documentação quando mudar uma regra, configuração ou interface.
5. Descreva as verificações realizadas e eventuais limitações.

Use uma instalação isolada para alterações que dependam do mundo, do banco ou de contas. Configurações pessoais, chaves privadas, dumps, logs de jogadores e resultados operacionais ficam fora do Git.

## Onde colocar cada coisa

- Sistemas próprios do projeto ficam em `data/custom/<sistema>/`, uma pasta por sistema, separados dos scripts da base 7.4 (que ficam em `data/actions`, `data/creaturescripts` etc.). A pasta junta tudo do sistema: `lib.lua` (carregada por `data/custom/init.lua`) e os scripts que os XMLs registram, com o nome do tipo: `creature.lua`, `action.lua`, `globalevent.lua`, `talkaction.lua`.
- Nos XMLs, um script de sistema próprio é registrado com o caminho a partir de `data/`, por exemplo `script="data/custom/market/creature.lua"`. Caminho sem `data/` continua relativo a `<tipo>/scripts/`.
- Sistema novo: crie a pasta em `data/custom/`, adicione o `dofile` do `lib.lua` em `data/custom/init.lua` e registre os eventos no XML do tipo.
- Testes vão na pasta da linguagem em [`tests/`](tests/README.md): `cpp/`, `lua/` ou `python/`.
- Módulos do cliente ficam em `client/modules/`. O site e o launcher de produção não fazem parte deste repositório.
- Registre mudanças visíveis para jogadores no [CHANGELOG](CHANGELOG.md).

## Verificações

Os workflows em [`.github/workflows/`](.github/workflows/) descrevem as verificações disponíveis de C++, Lua, Python, PHP e launcher. Escolha as que correspondem à mudança.

Para documentação, confira os links relativos e execute `git diff --check`. O [guia dos testes](tests/README.md) mostra como rodar cada suíte. Para alterações no servidor, as opções de testes em [`CMakeLists.txt`](CMakeLists.txt) permitem compilar suítes isoladas; indique no pull request quais foram executadas.

Os módulos em [`client/`](client/) precisam ser integrados a um cliente completo para validação da interface. Os componentes do portal também têm dependências externas, descritas no [guia de cliente e site](docs/client-and-web.md).
