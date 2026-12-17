# wsl-tabs

**Reabre as abas do Windows Terminal depois de um reboot ou queda.**

*[Read in English](README.md)*

![wsl-tabs demo](docs/demo.gif)

Se você trabalha com várias abas do WSL (ou várias sessões do Claude Code) e
o Windows reinicia para atualizar, o PC desliga por superaquecimento, o WSL
se atualiza ou você fecha o Windows Terminal sem querer, tudo se perde. O
"restaurar sessão anterior" do próprio Windows Terminal só grava o layout
quando a janela é fechada normalmente, então não ajuda depois de uma queda.

O `wsl-tabs` tira um retrato das suas abas a cada 30 minutos e, depois do
reboot, reabre o que falta, na mesma ordem, com o mesmo perfil e a mesma cor
de aba:

```
$ wsl-tabs -u

Abas do retrato de 30/11 13:50 que não estão abertas agora:
  1. [claude] Corrigir regressão do parser       ~/src/parser
  2. [claude] Notas da versão 2.4                ~/src/app
  3. [shell ] app                                ~/src/app  (rodava: npm run dev)
  4. [shell ] infra                              ~/work/infra

Reabrir? [S = todas / n = nenhuma / números, ex.: 1 3]
```

## Como cada aba volta

| A aba rodava | Ela reabre |
|---|---|
| [Claude Code](https://claude.com/claude-code) | na pasta onde o `claude` foi iniciado, com `claude --resume <mesma sessão>` |
| um shell | na mesma pasta |
| um comando (`npm run dev`, `top`…) | na pasta, com o comando no histórico: seta para cima para repetir. Ele **nunca** é executado sozinho. |
| um shell parado na `~` | não é reaberta |

Ao abrir o primeiro terminal depois de um reboot, a lista aparece sozinha.

## O que fica de fora

Só abas de verdade do Windows Terminal são salvas. Ficam de fora:

- o shell que o Docker Desktop abre na sua distro
- terminais do VS Code (eles herdam as variáveis do Windows Terminal da aba)
- painéis de tmux / screen
- terminais criados por programas dentro de uma aba, como agentes de IA
  rodando comandos com pty próprio, ou um Claude aberto por outro Claude

## Instalação

Requisitos: WSL 2 com systemd ativo, Windows Terminal, Python 3.8+.

```bash
git clone https://github.com/JoaoBueno/wsl-tabs.git ~/wsl-tabs
cd ~/wsl-tabs
./install.sh
```

O instalador copia o `wsl-tabs` para `~/.local/bin`, ativa um timer do
systemd `--user`, acrescenta um bloco marcado ao `~/.bashrc` e escolhe o
idioma pelo idioma do Windows. Opções: `--link` (link simbólico em vez de
cópia, para desenvolvimento), `--lang en|pt`.

systemd desligado? Coloque isto em `/etc/wsl.conf` e rode `wsl.exe --shutdown`:

```ini
[boot]
systemd=true
```

Desinstalar: `./uninstall.sh` (os retratos ficam; `--purge` apaga).

## Uso

```
wsl-tabs                 ajuda
wsl-tabs -l [N|todos]    lista os retratos salvos (padrão 10)
wsl-tabs -e [N|todos]    escolhe um retrato e reabre o que falta
wsl-tabs -u [-y]         reabre o que falta do retrato mais recente
wsl-tabs -f              salva um retrato agora
wsl-tabs -t              lista os trabalhos guardados
wsl-tabs -g NOME [-x]    guarda as abas de um trabalho com um nome (-x: e fecha)
wsl-tabs -a [NOME]       reabre um trabalho guardado (sem nome: escolher da lista)
wsl-tabs --esquecer NOME apaga um trabalho guardado
wsl-tabs --detalhes      explica como funciona
wsl-tabs --json          mostra o retrato atual (diagnóstico)
```

As opções em inglês também funcionam: `-p/--pick`, `-r/--restore`,
`-s/--snapshot`, `--list`, `--details`, `-P/--projects`, `-o/--open`, `--save`, `--forget`.

## Trabalhos guardados

Os retratos protegem contra quedas. Os trabalhos guardados servem para
estacionar um trabalho hoje e retomá-lo outro dia:

```
$ wsl-tabs -g parser -x

Abas abertas (marcadas: mesma cor desta aba):
  [x]  1. [claude] ● Corrigir regressão do parser  ~/src/parser
  [x]  2. [shell ] ● parser                        ~/src/parser  (rodava: cargo watch)
  [ ]  3. [claude] ● Notas da versão 2.4           ~/src/app

Guardar as marcadas como "parser" e fechá-las? [S = sim / números para marcar ou desmarcar, ex.: 3 4 / n = cancelar]
```

Uma semana depois, `wsl-tabs -a parser` traz essas abas de volta (mesma
ordem, cores e conversas do Claude Code). `wsl-tabs -a` lista o que está
guardado.

- **Quais abas vêm marcadas:** as que vieram desse trabalho antes; senão, as
  da mesma cor da aba de onde você rodou (então dê a cada trabalho uma cor de
  aba); senão, as do mesmo repositório git. Digite números para marcar ou
  desmarcar, Enter para guardar.
- Guardar de novo com o mesmo nome substitui. Trabalhos guardados nunca são
  apagados sozinhos (`wsl-tabs --esquecer NOME` apaga).
- O `-x` fecha as abas pelo botão de fechar de cada uma (UI Automation).
- O próprio Claude Code apaga conversas paradas há mais de
  `cleanupPeriodDays` (padrão 30) dias; aumente em `~/.claude/settings.json`
  se for estacionar trabalhos por mais tempo.

## Como funciona

- **Achar as abas:** cada aba do Windows Terminal rodando WSL é a líder de
  sessão de um `/dev/pts`, criada pelo processo relay do WSL e com
  `WT_SESSION` (única por aba) no ambiente. O `wsl-tabs` procura essas abas
  no `/proc`.
- **Claude Code:** as sessões vivas vêm de `~/.claude/sessions/<pid>.json`,
  conferidas com o horário de início do processo (arquivos velhos de um boot
  anterior são ignorados). É um formato interno do Claude Code: se ele mudar,
  as abas continuam voltando, só que como shells comuns.
- **Ordem das abas:** o WSL não enxerga a posição das abas, então o
  `wsl-tabs` pergunta à janela do Windows Terminal via UI Automation
  (PowerShell, ~1 s) e associa cada título a uma aba.
- **Cores das abas:** a cor escolhida no menu da aba só existe na memória do
  Windows Terminal, então o `wsl-tabs` renderiza a janela (`PrintWindow`) e
  lê os pixels de cada aba (abas não selecionadas são desenhadas com 30% de
  opacidade, o que é desfeito na conta). Se a janela estiver minimizada ou
  o mouse estiver sobre uma aba, fica a cor do retrato anterior. As abas
  reabrem com `--tabColor`.
- **Retratos:** `~/.local/state/wsl-tabs/snapshots/`, um JSON por mudança;
  ficam os 50 mais recentes. Um estado vazio nunca substitui um retrato útil.
- **Reabertura:** `wt.exe -w 0 new-tab -p <perfil> --tabColor <cor> wsl.exe --cd <pasta> …`.
  Cada aba nova avisa que abriu, e as que o Windows Terminal perdeu são
  reabertas uma vez.

## Configuração

`~/.config/wsl-tabs/config`:

```ini
lang=pt     # en | pt  (a variável WSL_TABS_LANG tem prioridade)
keep=50     # quantos retratos guardar
```

O intervalo fica no timer: `systemctl --user edit wsl-tabs-snapshot.timer`.

## Licença

MIT
