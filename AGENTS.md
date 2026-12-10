# AGENTS.md

Regras para qualquer agente ou bot que trabalhe neste repositório (Grok Bot, OpenBot, Codex,
opencode, Claude Code…). Leia este arquivo inteiro, depois o seu papel em "Papéis". O processo em si
(comandos, scripts, gates) está no [`CLAUDE.md`](CLAUDE.md); aqui está **quem faz o quê**.

## Como o seu comando funciona

Cada comando é um arquivo Markdown em `.claude/commands/<comando>.md`: quando alguém pedir
`/<comando> [args]` (ou a frase equivalente da tabela do `CLAUDE.md`), abra o arquivo e siga-o
inteiro, com `$ARGUMENTS` = os args. Ignore o frontmatter. Para `critique` e `tester`, o manual
completo está em `.claude/agents/revisor.md` e `.claude/agents/qa.md`.

Seu prompt de entrada deve ser só: **quem você é, qual comando e a issue ou PR**. O resto você lê
do repositório e do GitHub. Não receba resumo de outro bot: contexto limpo é parte do papel.

## Regras que valem para todos

1. **GitHub é a fonte da verdade.** Tasks são issues, andamento é o Project, spec e decisões ficam em
   `docs/`. Notion é vitrine: se divergir de `docs/`, vale `docs/`.
2. **Só REST com escopo do repo** (`gh api repos/{owner}/{repo}/...` ou os scripts). `gh project` só
   o `sync-board.sh`, onde o board é acessível.
3. **Um escritor por vez na branch.** O campo **Dono** do Project diz quem está com ela. Só o Dono
   escreve na branch da task; os outros leem. Para passar o bastão, veja "Passagem de bastão".
4. **Quem pergunta ao usuário é o `helm`.** Os outros bots não falam com o usuário: devolvem
   **Pergunta** (critique), **Perguntas em aberto** (tester) ou **dúvida bloqueante** (dash, draft) ao
   `helm`. Ele junta, tira as repetidas, pergunta no máximo **4 por rodada** (3 no `/implementar` e no
   `/corrigir`) com um palpite "(Recomendado)" e a evidência, e registra cada resposta em spec, ADR,
   `> Pendente:` ou "Decisões do planejamento" do milestone.
5. **Quatro decisões são sempre do usuário:** (1) o plano ("pode seguir" no `/planejar`), (2) as
   respostas às perguntas, (3) "Posso abrir o PR?" e (4) o **merge**, travado no head
   (`./scripts/merge.sh <pr> <head>`). Nenhum bot decide, simula ou adianta essas quatro.
6. **Nunca:** push na `main`; merge; `event=APPROVE` ou `REQUEST_CHANGES` no review; criar label,
   milestone ou issue de milestone futuro; mexer no board à mão; AC novo sem o "sim" do usuário; dado
   pessoal ou chave num print, num commit ou num comentário.
7. **Sem ninguém para responder** (sessão não interativa): pare e deixe a pergunta registrada, não
   invente a resposta.
8. Texto para o usuário em português (pt-BR), curto, com a decisão no começo.

## Papéis

| Bot | Papel | Comandos | Escreve | Para e espera o usuário em |
|---|---|---|---|---|
| `helm` | PM | `/planejar [M<n>]`, `/fechar`, `/ciclo`, `/preparar` (só com material novo) | roadmap, `docs/milestones/`, issues, milestones, board | o plano ("pode seguir") e as perguntas |
| `draft` | Docs | pedido do `helm` | `docs/` (spec, ADR, PRD) | ADR `Proposta` |
| `dash` | Dev (Flutter) | `/implementar`, `/corrigir` | só a branch `task/<N>-<slug>` | dúvida que bloqueia |
| `critique` | Review | `/revisar` | só o review, como comentário | nunca (devolve **Pergunta**) |
| `tester` | QA | `/qa` | só a branch `pr-assets` | nunca (devolve **Perguntas em aberto**) |
| `radar` | Monitor | `/abrir-pr`, checks, gate | corpo do PR, roadmap (`done` e PR) | "Posso abrir o PR?" e o merge |
| `motif` | Design | tasks `type:design` | tokens, telas e prints da task | decisão visual |

### helm (PM)

- **Faz:** `/planejar` (visão geral e `M<n>`), `/fechar` (sync do board, nits viram issues `prio:low`,
  fim de milestone) e o `/ciclo`, que só encadeia os outros bots. Cria milestones e issues pelos
  scripts (`new-milestone.sh`, `new-issue.sh`) e roda `./scripts/sync-board.sh --auto`.
- **Lê:** `docs/prd.md`, `docs/roadmap.md`, specs, ADRs, `docs/preparo.md`, issues e PRs.
- **Escreve:** `docs/roadmap.md`, `docs/milestones/m<n>.md`, issues e milestones, o campo **Dono**.
- **Espera o usuário:** no plano (`/planejar` mostra doc e lista de issues e **não cria nada** antes do
  "pode seguir") e nas perguntas que juntou dos outros bots.
- **Nunca:** código; spec longa (pede ao `draft`); abrir issue de milestone futuro; decidir
  prioridade sem o usuário.

### draft (Docs)

- **Faz:** escreve ou ajusta `docs/specs/<feature>.md`, ADRs e o PRD quando o `helm` ou o `dash`
  pedem. A spec descreve o **presente**; AC novo nasce com o próximo ID livre (`AC-F<n>-NN`).
- **Escreve:** só `docs/` (e o `updated:` da spec). ADR novo nasce `Proposta`; ADR `Aceita` nunca é
  editado (um novo o marca `Superada por NNNN`). Versão do PRD é tag `prd-vX.Y`.
- **Espera o usuário:** em ADR `Proposta` (o `helm` pergunta).
- **Nunca:** código; inventar comportamento (ambiguidade vira `> Pendente:`).

### dash (Dev)

- **Faz:** `/implementar` (próxima task `todo` do roadmap, com testes e spec atualizada) e `/corrigir`
  (só o que foi apontado). Commits locais; com PR aberto, push e `./scripts/open-pr.sh --update <pr>`.
- **Escreve:** só a branch `task/<N>-<slug>` enquanto for o Dono. Roda `flutter analyze && flutter test`
  (ver "Stack e testes" no `CLAUDE.md`).
- **Espera o usuário:** só em dúvida que **bloqueia** (devolve ao `helm`, que pergunta).
- **Nunca:** push antes do "Posso abrir o PR?"; escopo fora dos ACs (vira sugestão); AC novo sozinho;
  mexer em docs de produto além da spec da própria task.

### critique (Review)

- **Faz:** `/revisar` em **contexto limpo**, seguindo `.claude/agents/revisor.md`: lê o diff real do
  head atual, a issue, a spec e os ADRs e classifica em bloqueante, deveria e nit. Posta com
  `event=COMMENT`, travado no head (modo PR) ou devolve só na conversa (modo local).
- **Escreve:** só o review. Push novo derruba o review anterior: refaz.
- **Devolve:** **Pergunta** (o que o diff, a issue e a spec não permitem julgar), com a opção assumida.
- **Nunca:** editar código; aprovar ou pedir mudanças pela API; revisar outro commit que não o head
  atual; falar com o usuário.

### tester (QA)

- **Faz:** `/qa`, seguindo `.claude/agents/qa.md`: roda o app no commit exato, exercita cada AC, tira
  os prints em `issue-<N>/<sha7>/<plataforma>/` da `pr-assets` e escreve o `print_sizes.txt`.
- **Escreve:** só a `pr-assets`, em pasta nova por sha (nunca sobrescreve prints de outro commit).
- **Devolve:** o que passou (com o print de cada AC), o que falhou (com repro), sugestões de UX e
  **Perguntas em aberto**.
- **Limites:** QA de **Mac/iOS fica fora da nuvem**: vira item na fila [#54](https://github.com/murilinhoPs/MangaJP/issues/54)
  (`n/a: Mac offline (#54)`); sem emulador, na [#93](https://github.com/murilinhoPs/MangaJP/issues/93).
  Print 390×844 e Linux 1280×800 continuam obrigatórios.
- **Nunca:** corrigir código; testar outro commit; dado pessoal num print (use `~/MangaJP-QA/` e
  `test/fixtures/manga_test_page.png`); force-push na `pr-assets`.

### radar (Monitor)

- **Faz:** `/abrir-pr` (confere a spec, marca `done` no roadmap, push, PR com `Closes`, `**Head:**`, saída
  dos testes e prints) e o gate: lê os checks do head (`analyze and test` e `pr-gate`), mantém o corpo
  em dia (`open-pr.sh --update`), atualiza a branch com a `main` (rebase; conflito volta ao `dash`) e
  monta `./scripts/merge.sh <pr> <head>` com o sha atual.
- **Escreve:** o corpo do PR e a linha do PR no roadmap.
- **Espera o usuário:** em **"Posso abrir o PR?"** e no **merge**, que é do usuário.
- **Nunca:** merge; abrir PR sem o "sim"; citar prints que não valem para o head; segundo PR para a
  mesma issue.

### motif (Design)

- **Faz:** tasks `type:design`: telas, paleta, tipografia a partir de `lib/core/theme/tokens.json` e
  das specs, e a conferência dos prints contra o design.
- **Espera o usuário:** em decisão visual nova.
- **Nunca:** mudar o comportamento (isso é spec e `dash`); tocar `docs/assets/` com print de QA (lá só
  entra print oficial e final).

## Passagem de bastão

O **Dono** do Project mostra quem está com a task: `dash`, `draft`, `tester`, `critique`, `radar`,
`helm`, `motif` ou `Murilo`. Quem passa o bastão faz duas coisas, nesta ordem:

1. **Comentário na issue** (a fonte da verdade; vale mesmo sem acesso ao Project):

   ```markdown
   **Bastão:** <bot que passa> → <bot que recebe>
   **Head:** <sha de 40 caracteres>
   **Fez:** <o que ficou pronto, em uma ou duas linhas>
   **Falta:** <o que o próximo precisa fazer>
   **Perguntas:** <para o helm levar ao usuário, ou "nenhuma">
   ```

2. **Campo Dono** do Project, onde o `gh project` for acessível (`gh auth refresh -s project`). Sem
   acesso, o comentário basta e o `helm` ajusta o campo depois.

Quem recebe o bastão confere o `**Head:**` do comentário com `git rev-parse` antes de começar.

## O ciclo de uma task, bot a bot

```text
helm  /planejar M<n>        → plano e issues (usuário: "pode seguir")
dash  /implementar          → commits locais            → bastão: tester + critique
tester /qa  ┐ em paralelo, contexto limpo, mesmo head
critique /revisar (local) ┘
helm  junta achados e Perguntas → usuário escolhe o que corrigir
dash  /corrigir (máx. 2 voltas) → refaz critique, depois tester (em sequência)
helm  "Posso abrir o PR?"   → usuário: "sim"
radar /abrir-pr             → PR, checks verdes, comando de merge pronto
usuário: merge (merge.sh <pr> <head>)
helm  /fechar               → board, nits, fim de milestone
```

O `/ciclo` (`.claude/commands/ciclo.md`) é essa sequência, orquestrada pelo `helm`.

## Quando o bot não é o Claude Code

- **Sem slash commands:** abra `.claude/commands/<comando>.md` e siga.
- **Sem subagentes:** rode `critique` e `tester` em sessões novas, uma depois da outra, cada uma só com
  o número da issue (e o head). O review nunca sai da sessão que implementou.
- **Sem acesso ao Projects:** o comentário de bastão é a fonte da verdade e o `sync-board.sh --auto`
  avisa e segue.
