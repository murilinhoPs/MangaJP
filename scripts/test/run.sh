#!/usr/bin/env bash
# Testes dos scripts com gh simulado (scripts/test/bin/gh).
# Cada teste roda numa cópia do repo, com origin https://github.com/acme/proj
# e um repo bare local no lugar do GitHub para o push.
#
# Uso: ./scripts/test/run.sh
set -euo pipefail

# shellcheck source=scripts/test/helpers.sh
source "$(dirname "$0")/helpers.sh"

echo "repo_slug"
(
  source "$SRC/scripts/lib.sh"
  cd "$WORK" && git init -q slug && cd slug
  for url in git@github.com:acme/proj.git https://github.com/acme/proj https://github.com/acme/proj.git/ \
    http://local_proxy@127.0.0.1:4444/git/acme/proj; do
    git remote remove origin 2>/dev/null || true
    git remote add origin "$url"
    check "$url" test "$(repo_slug)" = acme/proj
  done
  check "GITHUB_REPOSITORY tem prioridade" test "$(GITHUB_REPOSITORY=o/r repo_slug)" = o/r
  exit "$fail"
) || fail=$((fail + 1))

echo "new-issue.sh"
setup new
a="$(./scripts/new-issue.sh --title "[feat] A" --body-file "$(body a)" --milestone "M1 — MVP" --labels "type:feature, area:x")"
b="$(./scripts/new-issue.sh --title "[chore] B" --body-file "$(body b)" --milestone M0 --labels type:chore)"
c="$(./scripts/new-issue.sh --title "[feat] C" --body-file "$(body c)" --milestone "M1 — MVP" --labels type:feature --after "$b")"
d="$(./scripts/new-issue.sh --title "[feat] D | E" --body-file "$(body d)" --milestone "M1 — MVP" --labels type:feature)"
check "imprime os números" test "$a $b $c $d" = "1 2 3 4"
check "título, milestone e labels" test "$(jq -c '.[0] | [.title, .milestone.title, [.labels[].name]]' "$GH_STATE/issues.json")" \
  = '["[feat] A","M1 — MVP",["type:feature","area:x"]]'
check "corpo da issue = --body-file" test "$(jq -r '.[0].body' "$GH_STATE/issues.json")" = "$(cat "$GH_STATE/a.md")"
check "fim do milestone e --after, com Ordem renumerada" test "$(rows | paste -sd ' ')" \
  = "1|#2|[chore] B|todo|specs/b.md| 2|#3|[feat] C|todo|specs/c.md| 3|#1|[feat] A|todo|specs/a.md| 4|#4|[feat] D / E|todo|specs/d.md|"
check "--after de outro milestone entra logo depois dele (seção M0)" test "$(section 'M0 — Fundação e spike' | cut -d'|' -f2 | paste -sd ' ')" = "#2 #3"
jq '. += [{"number":9,"title":"[bug] Quebrou","body":"**Spec:** docs/specs/a.md  (F1)\r\n","milestone":{"number":4,"title":"M1 — MVP"},"labels":[{"name":"type:bug"}],"state":"open"}]' \
  "$GH_STATE/issues.json" > "$GH_STATE/x" && mv "$GH_STATE/x" "$GH_STATE/issues.json"
e="$(./scripts/new-issue.sh --existing 9 --after 1)"
e2="$(./scripts/new-issue.sh --existing 9)"
check "--existing põe a issue no roadmap" test "$e:$e2:$(rows | sed -n 4p)" = "9:9:4|#9|[bug] Quebrou|todo|specs/a.md|"
check "--existing duas vezes não duplica a linha" test "$(grep -c '| #9 |' "$R")" = 1
posts="$(count 'API POST repos/acme/proj/issues$')"
check "milestone inexistente falha antes de criar" bash -c "! ./scripts/new-issue.sh --title '[feat] X' --body-file $GH_STATE/a.md --milestone M9 --labels type:feature"
check "--after inexistente falha antes de criar" bash -c "! ./scripts/new-issue.sh --title '[feat] X' --body-file $GH_STATE/a.md --milestone M1 --labels type:feature --after 77"
check "título sem [feat]/[bug]/[chore]/[docs] falha" bash -c "! ./scripts/new-issue.sh --title 'X' --body-file $GH_STATE/a.md --milestone M1 --labels type:feature"
check "nenhuma issue criada nos erros" test "$(count 'API POST repos/acme/proj/issues$')" = "$posts"
check "só rotas repos/acme/proj e nada de GraphQL" no_graphql

echo "new-milestone.sh (CA-G5)"
: > "$GH_LOG"
m1="$(./scripts/new-milestone.sh "M1 — MVP")"
m2a="$(./scripts/new-milestone.sh "M2 — Pagamentos")"
m2b="$(./scripts/new-milestone.sh "M2 — Pagamentos")"
check "milestone que já existe: só imprime o número, sem criar" test "$m1" = 4
check "milestone novo: cria e imprime o número" test "$m2a" = 5
check "idempotente: rodar de novo não cria outro" test "$m2b:$(count '^API POST repos/acme/proj/milestones$')" = "5:1"
jq 'map(if .number == 5 then .state = "closed" else . end)' "$GH_STATE/milestones.json" > "$GH_STATE/x" && mv "$GH_STATE/x" "$GH_STATE/milestones.json"
check "acha também milestone fechado (state=all)" test "$(./scripts/new-milestone.sh "M2 — Pagamentos"):$(count '^API POST repos/acme/proj/milestones$')" = "5:1"
check "título fora do formato \"M<n> — <nome>\" falha" bash -c '! ./scripts/new-milestone.sh "M3 Sem travessão"'
check "só rotas repos/acme/proj e nada de GraphQL" no_graphql

echo "task-status.sh"
: > "$GH_LOG"
./scripts/task-status.sh 3 doing >/dev/null
check "status doing no roadmap" test "$(rows | sed -n 2p)" = "2|#3|[feat] C|doing|specs/c.md|"
./scripts/task-status.sh 3 done >/dev/null
check "status done no roadmap" test "$(rows | sed -n 2p)" = "2|#3|[feat] C|done|specs/c.md|"
check "review não é status do roadmap" bash -c '! ./scripts/task-status.sh 3 review'
check "issue fora do roadmap falha" bash -c '! ./scripts/task-status.sh 77 doing'
check "status inválido falha" bash -c '! ./scripts/task-status.sh 3 feito'
check "sem label nem API: task-status não chama o GitHub" test "$(count '^API'):$(count '^gh project')" = "0:0"
printf 'OWNER=acme\nPROJECT_NUMBER=7\n' > scripts/board.conf
o="$(./scripts/task-status.sh 3 doing)"
check "sem acesso ao Projects (nuvem): avisa e segue" grep -qF "board não sincronizado; rode ./scripts/sync-board.sh localmente" <<<"$o"
check "sem acesso ao Projects, não mexe no board" test "$(count 'project item-edit')" = 0
GH_LOCAL=1 ./scripts/task-status.sh 3 doing >/dev/null
check "com acesso ao Projects (local), sincroniza" test "$(count 'project item-edit')" -gt 0
rm scripts/board.conf

echo "open-pr.sh"
setup pr
n="$(./scripts/new-issue.sh --title "[feat] Login" --body-file "$(body auth)" --milestone M1 --labels type:feature)"
git commit -qam "roadmap" && git push -q
git worktree add -q --orphan -b pr-assets "$WORK/assets" 2>/dev/null || { git switch -q --orphan pr-assets && git switch -q -; }
(cd "$WORK/assets" && git commit -q --allow-empty -m pr-assets && git push -q origin pr-assets)
# Prints em pr-assets/issue-<n>/<pasta>/ com "commit: <sha>". assets <pasta> <sha>
assets() { (cd "$WORK/assets" && mkdir -p "issue-$n/$1" && printf 'commit: %s\nac-f1-01.png  1x1  %064d\n' "$2" 0 > "issue-$n/$1/print_sizes.txt" \
  && git add -A && git commit -qm "prints $1" && git push -q origin pr-assets); }
git switch -qc "task/$n-login"
./scripts/task-status.sh "$n" doing >/dev/null
mkdir -p docs/specs && echo "# F1" > docs/specs/auth.md && echo app > app.txt
git add -A && git commit -qm "Login"
CODE_SHA="$(git rev-parse HEAD)"
./scripts/task-status.sh "$n" done >/dev/null
git commit -qam "Marca #$n como done no roadmap" && git push -qu origin "task/$n-login"
DONE_SHA="$(git rev-parse HEAD)"
echo "Tela de login." > "$GH_STATE/summary.md"
printf 'PASS login\n' > "$GH_STATE/tests.txt"
check "sem prints que valham e sem --prints falha antes de criar" \
  bash -c "! ./scripts/open-pr.sh $n --summary-file $GH_STATE/summary.md --tests-file $GH_STATE/tests.txt"
check "sem --tests nem --tests-file falha" bash -c "! ./scripts/open-pr.sh $n --summary-file $GH_STATE/summary.md --prints 'n/a: x'"
check "nenhum PR criado nos erros" test "$(count 'API POST repos/acme/proj/pulls$')" = 0
# /qa tirou os prints no commit de código; o commit do done veio depois (só docs).
assets "${CODE_SHA:0:7}" "$CODE_SHA"
url="$(./scripts/open-pr.sh "$n" --tests-file "$GH_STATE/tests.txt" < "$GH_STATE/summary.md")"
PR=$((n + 1))
FINAL_SHA="$(git rev-parse HEAD)"
check "imprime a URL do PR" test "$url" = "https://github.com/acme/proj/pull/$PR"
check "título da issue e branches" test "$(jq -c '.[0] | [.title, .head.ref, .base.ref]' "$GH_STATE/pulls.json")" \
  = "[\"[feat] Login\",\"task/$n-login\",\"main\"]"
pr_body="$(jq -r '.[0].body' "$GH_STATE/pulls.json")"
has_line() { grep -qxF -- "$1" <<<"$pr_body"; }
check "corpo: Closes" has_line "Closes #$n"
check "corpo: spec atualizada na branch" has_line "**Spec:** docs/specs/auth.md (atualizada)"
check "corpo: resumo" has_line "Tela de login."
check "corpo: AC da issue" test "$(grep -c '^- \[ \] AC-F1-0[12]' <<<"$pr_body")" = 2
check "corpo: saída dos testes + sha curto" test "$(has_line 'PASS login' && grep -c "git rev-parse --short HEAD\`: ${DONE_SHA:0:7}" <<<"$pr_body")" = 1
check "corpo: prints do commit de código (só docs depois)" grep -qF "pr-assets/issue-$n/${CODE_SHA:0:7}/" <<<"$pr_body"
check "corpo: Registro" test "$(has_line '- Testado por: usuário + Claude' && grep -c '^- Arquivos alterados: .*`app.txt`' <<<"$pr_body")" = 1
check "corpo: sem placeholders do template" bash -c '! grep -qE "<sha de 40|AC-\.\.\.|^pr-assets/issue-<N>|saída real" <<<"$0"' "$pr_body"
check "corpo: Tipo código" has_line "**Tipo:** código"
check "número do PR na coluna PR, com status done" test "$(rows)" = "1|#$n|[feat] Login|done|specs/auth.md|#$PR"
check "commit 'Registra PR' só no roadmap, com push" \
  test "$(git log -1 --format=%s):$(git diff --name-only HEAD~1 HEAD):$(git rev-list --count '@{u}..HEAD')" = "Registra PR #$PR no roadmap:docs/roadmap.md:0"
check "Head do corpo = head depois do commit do PR" has_line "**Head:** $FINAL_SHA"
url2="$(./scripts/open-pr.sh "$n" </dev/null)"
check "segunda execução não abre outro PR nem faz commit" \
  test "$url2:$(count 'API POST repos/acme/proj/pulls$'):$(git rev-parse HEAD)" = "$url:1:$FINAL_SHA"
check "só rotas repos/acme/proj e nada de GraphQL" no_graphql

echo "pr-gate.sh (CA-C1)"
# Evento pull_request montado a partir do PR simulado.
event() { gh api "repos/acme/proj/pulls/$PR" 2>/dev/null | jq '{pull_request: (. + {base: {ref: "main"}})}' > "$GH_STATE/event.json"; }
gate() { GITHUB_EVENT_PATH="$GH_STATE/event.json" ./scripts/pr-gate.sh; }
event
check "passa: prints do commit de código, depois só docs (done + Registra PR)" gate
o="$(gate 2>&1 || true)"
check "diz que os prints valem porque só mudou docs" grep -q "ok: prints de pr-assets/issue-$n/${CODE_SHA:0:7}/ (${CODE_SHA:0:7}) valem para o head" <<<"$o"
echo "detalhe" >> docs/specs/auth.md && git commit -qam "Ajusta spec" && git push -q
event
o="$(gate 2>&1 || true)"
check "falha com Head divergente depois de um push" grep -q "::error::Head do corpo desatualizado" <<<"$o"
check "a mensagem diz para rodar open-pr.sh --update" grep -qF "./scripts/open-pr.sh --update $PR" <<<"$o"
old_body="$(jq -r --argjson p "$PR" '.[] | select(.number == $p) | .body' "$GH_STATE/pulls.json")"
warn="$(./scripts/open-pr.sh --update "$PR" 2>&1 >/dev/null)"
new_body="$(jq -r --argjson p "$PR" '.[] | select(.number == $p) | .body' "$GH_STATE/pulls.json")"
check "--update reescreve o Head" grep -qxF "**Head:** $(git rev-parse HEAD)" <<<"$new_body"
check "--update não mexe no resto do corpo" test "$(diff <(echo "$old_body") <(echo "$new_body") | grep -c '^[<>]')" = 2
check "--update sem aviso quando só docs mudou" test -z "$warn"
check "--update usa PATCH em repos/acme/proj/pulls/N" grep -q "^API PATCH repos/acme/proj/pulls/$PR$" "$GH_LOG"
event
check "passa depois do --update (prints valem: só docs mudou)" gate
echo "mais código" >> app.txt && git commit -qam "Corrige login" && git push -q
NEW_SHA="$(git rev-parse HEAD)"
warn="$(./scripts/open-pr.sh --update "$PR" 2>&1 >/dev/null)"
check "--update avisa que os prints não valem depois de mudar código" grep -q "não vale para o head ${NEW_SHA:0:7}" <<<"$warn"
event
o="$(gate 2>&1 || true)"
check "falha com prints de antes de uma mudança de código" \
  grep -q "::error::Os prints de pr-assets/issue-$n/${CODE_SHA:0:7}/ são do commit ${CODE_SHA:0:7}, e o código mudou" <<<"$o"
assets "${NEW_SHA:0:7}" "$NEW_SHA"
./scripts/open-pr.sh --update "$PR" >/dev/null 2>&1
event
check "--update aponta para a pasta de prints nova" grep -qF "pr-assets/issue-$n/${NEW_SHA:0:7}/" <<<"$(jq -r '.pull_request.body' "$GH_STATE/event.json")"
check "passa com prints do head novo" gate
assets "abcdef0" "$NEW_SHA"
jq '.pull_request.body |= gsub("issue-[0-9]+/[0-9a-f]{7}/"; "issue-'"$n"'/abcdef0/")' "$GH_STATE/event.json" > "$GH_STATE/x" && mv "$GH_STATE/x" "$GH_STATE/event.json"
o="$(gate 2>&1 || true)"
check "falha com pasta que não bate com o commit do print_sizes.txt" grep -q "::error::A pasta pr-assets/issue-$n/abcdef0/ não bate com o commit ${NEW_SHA:0:7}" <<<"$o"
event
jq '.pull_request.body |= sub("\\*\\*Head:\\*\\*[^\n]*\n"; "")' "$GH_STATE/event.json" > "$GH_STATE/x" && mv "$GH_STATE/x" "$GH_STATE/event.json"
o="$(gate 2>&1 || true)"
check "falha sem a linha Head" grep -q "::error::O corpo do PR não tem a linha \*\*Head:\*\*" <<<"$o"
check "só rotas repos/acme/proj e nada de GraphQL" no_graphql

echo "merge.sh (D4)"
o="$(./scripts/merge.sh "$PR" "$NEW_SHA")"
check "merge squash travado no head, por REST" \
  grep -qF "BODY PUT repos/acme/proj/pulls/$PR/merge {\"merge_method\":\"squash\",\"sha\":\"$NEW_SHA\"}" "$GH_LOG"
check "imprime o resultado" grep -q "Pull Request successfully merged" <<<"$o"
check "head mudou depois da conferência: o merge é recusado" bash -c "! ./scripts/merge.sh $PR $DONE_SHA"
check "sha curto é recusado antes de chamar a API" bash -c "! ./scripts/merge.sh $PR ${NEW_SHA:0:7}"
check "só rotas repos/acme/proj e nada de GraphQL" no_graphql

echo "PR só de docs (CA-C4)"
setup docs
n="$(./scripts/new-issue.sh --title "[docs] Spec" --body-file "$(body a)" --milestone M1 --labels type:docs)"
git commit -qam roadmap && git push -q
git switch -qc "task/$n-spec"
mkdir -p docs/specs && echo "# F1" > docs/specs/a.md && git add -A && git commit -qm spec
check "só docs/: só docs" ./scripts/docs-only.sh main HEAD
echo "x" >> README.md && git commit -qam readme
check "*.md fora de docs/: só docs" ./scripts/docs-only.sh main HEAD
git switch -qc claude-md
echo "x" >> CLAUDE.md && git commit -qam claude
check "CLAUDE.md conta como código" bash -c '! ./scripts/docs-only.sh main HEAD'
git switch -q "task/$n-spec" && git switch -qc script
echo "x" > scripts/novo.sh && git add -A && git commit -qm script
check "script conta como código" bash -c '! ./scripts/docs-only.sh main HEAD'
git switch -q "task/$n-spec"
git push -qu origin "task/$n-spec"
echo "Spec da F1." | ./scripts/open-pr.sh "$n" --coauthor "Ana <ana@x.dev>" --coauthor "Bia <bia@x.dev>" >/dev/null
pr_body="$(jq -r '.[0].body' "$GH_STATE/pulls.json")"
check "PR só de docs abre sem --tests nem prints" test "$(count 'API POST repos/acme/proj/pulls$')" = 1
check "corpo: Tipo só docs" has_line "**Tipo:** só docs (dispensa prints e QA)"
check "corpo: prints e testes n/a" test "$(grep -cx 'n/a: PR só de docs' <<<"$pr_body")" = 2
check "Co-authored-by são as últimas linhas, depois de uma linha em branco (C2)" \
  test "$(tail -n 3 <<<"$pr_body" | paste -sd '|')" = "|Co-authored-by: Ana <ana@x.dev>|Co-authored-by: Bia <bia@x.dev>"
check "corpo: sem o comentário de coautoria do template" bash -c '! grep -q "<!-- Co-authored-by" <<<"$0"' "$pr_body"
PR="$(jq -r '.[0].number' "$GH_STATE/pulls.json")"
event
jq '.pull_request.body += "\n\npr-assets/issue-1/0000000/"' "$GH_STATE/event.json" > "$GH_STATE/x" && mv "$GH_STATE/x" "$GH_STATE/event.json"
check "pr-gate: PR só de docs pula a checagem de prints" gate
jq --arg h "$(printf '%040d' 0)" '.pull_request.head.sha = $h' "$GH_STATE/event.json" > "$GH_STATE/x"
check "pr-gate: PR só de docs ainda confere o Head" bash -c '! GITHUB_EVENT_PATH="$0" ./scripts/pr-gate.sh' "$GH_STATE/x"

echo "sync-board.sh com BOARD=nao (CA-M2)"
echo BOARD=nao > scripts/board.conf
for a in "" --auto; do
  : > "$GH_LOG"
  o="$(./scripts/sync-board.sh $a; echo "rc=$?")"
  check "BOARD=nao ${a:-sem --auto}: sai 0, nada a sincronizar, sem chamar o gh" \
    bash -c 'test "$0" = "$(printf "Sem board (BOARD=nao em scripts/board.conf): nada a sincronizar.\nrc=0")" && test ! -s "$1"' "$o" "$GH_LOG"
done
: > "$GH_LOG"
./scripts/task-status.sh 1 doing >/dev/null 2>&1
check "task-status.sh com BOARD=nao: muda o status e não chama gh project" \
  test "$(source scripts/lib.sh && roadmap_get "$R" 1 status):$(count 'project')" = "doing:0"

echo "sync-board.sh (D3)"
setup sync
printf 'OWNER=acme\nPROJECT_NUMBER=7\n' > scripts/board.conf
o="$(./scripts/sync-board.sh --auto)"
check "--auto sem acesso ao Projects (nuvem): avisa e sai sem erro" grep -qF "board não sincronizado; rode ./scripts/sync-board.sh localmente" <<<"$o"
rm scripts/board.conf
check "--auto sem board.conf sai sem erro" ./scripts/sync-board.sh --auto
check "sem --auto e sem board.conf falha" bash -c '! ./scripts/sync-board.sh'
printf 'OWNER=acme\nPROJECT_NUMBER=7\n' > scripts/board.conf
cat > "$R" <<'MD'
---
updated: 2026-01-01
---

# Roadmap

## Milestones

### M0 — Fundação e spike
- **Escopo:** F1 | F2, riscos #3 e #4
- **Critério de saída:** go/no-go
| 9 | #99 | prosa com cara de linha | todo | | |

| Ordem | Issue | Título | Status | Spec | PR |
|---|---|---|---|---|---|
| 8 | #98 | tabela fora da seção de issues | doing | | |

### M1 — MVP
- **Objetivo:** F3 | F4 (#5)

## Issues por milestone

### M0 — Fundação e spike

| Ordem | Issue | Título | Status | Spec | PR |
|---|---|---|---|---|---|
| 1 | #10 | [chore] Setup | todo | — | |
| 2 | #11 | [feat] Dois | doing | specs/a.md | |

| Risco | Nota |
|---|---|
| #97 | tabela sem o cabeçalho Ordem/Issue |

### M1 — MVP

| Ordem | Issue | Título | Status | Spec | PR |
|---|---|---|---|---|---|
| 3 | #12 | [feat] Três | done | specs/a.md | #20 |
| 4 | #13 | [feat] Quatro | done | specs/a.md | |
| 5 | #14 | [feat] Cinco | todo | specs/a.md | |
| 6 | #15 | [feat] Seis | todo | specs/a.md | |
| 7 | #16 | [feat] Sete | doing | specs/a.md | |
MD
# #12 e #15 fechadas; PRs abertos fecham #10 e #16.
jq -n '[10,11,12,13,14,15,16] | map({number: ., state: (if . == 12 or . == 15 then "closed" else "open" end), labels: []})' > "$GH_STATE/issues.json"
echo '[{"number":21,"body":"Closes #10\n\n**Spec:** —"},{"number":22,"body":"fixes #16"}]' > "$GH_STATE/pulls.json"
echo '{"items":[{"id":"PVTI_12","content":{"type":"Issue","repository":"acme/proj","number":12}}]}' > "$GH_STATE/items.json"
export GH_LOCAL=1
./scripts/sync-board.sh >/dev/null
etapa() { grep -q "item-edit --project-id PVT_1 --id PVTI_$1 --field-id F_ETAPA --single-select-option-id O_$2" "$GH_LOG"; }
check "1. issue fechada → done" etapa 12 done
check "1. issue fechada vence o status do roadmap (todo)" etapa 15 done
check "2. PR aberto que fecha a issue → review" etapa 10 review
check "2. PR aberto vence o doing do roadmap" etapa 16 review
check "3. roadmap doing sem PR → doing" etapa 11 doing
check "3. roadmap done sem PR (PR ainda não aberto) → doing" etapa 13 doing
check "4. senão → todo" etapa 14 todo
check "Ordem vem da coluna Ordem" grep -q 'id PVTI_16 --field-id F_ORDEM --number 7' "$GH_LOG"
check "só adiciona ao board o que não está lá" test "$(count 'project item-add')" = 6
check "ignora a seção Milestones e tabelas sem Ordem/Issue, mesmo com | e # (CA-G1)" \
  bash -c '! grep -qE "PVTI_9[789]|issues/9[789]" "$0"' "$GH_LOG"
check "sem label: nenhuma rota de labels" bash -c '! grep -q "labels" "$0"' "$GH_LOG"
check "sem GITHUB_REPOSITORY, usa o remote; só rotas do repo" only_repo_routes
: > "$GH_LOG"
GITHUB_REPOSITORY=acme/proj ./scripts/sync-board.sh --auto >/dev/null
check "--auto com acesso ao Projects sincroniza (fluxo local, CA-8)" test "$(count 'project item-edit')" = 14
export GH_LOCAL=0

echo "hotfix e retomada (CA-J2)"
setup hotfix
cat > "$R" <<'MD'
## Milestones

### M1 — MVP
- **Objetivo:** x

## Issues por milestone

### M1 — MVP

| Ordem | Issue | Título | Status | Spec | PR |
|---|---|---|---|---|---|
| 1 | #1 | [feat] Um | done | — | #4 |
| 2 | #2 | [feat] Dois | doing | — | |
| 3 | #3 | [feat] Três | todo | — | |
MD
ms='{"number":4,"title":"M1 — MVP"}'
jq -n --argjson ms "$ms" '[{number:1,state:"closed"},{number:2,state:"open"},{number:3,state:"open"},{number:9,title:"[bug] Hotfix",body:"",state:"open"}] | map(. + {milestone:$ms, labels:[]})' > "$GH_STATE/issues.json"
check "sem argumento: retoma a task doing (anterior fechada)" test "$(./scripts/next-task.sh 2>/dev/null)" = 2
o="$(./scripts/next-task.sh 9 2>&1 >/dev/null; echo "rc=$?")"
check "/implementar <N> com outra task doing: pede confirmação (sai com 2)" \
  bash -c 'grep -q "A task #2 está em andamento; faço o hotfix #9 antes?" <<<"$0" && grep -q "rc=2" <<<"$0"' "$o"
./scripts/new-issue.sh --existing 9 --after 1 >/dev/null
./scripts/task-status.sh 9 doing >/dev/null
check "a linha do hotfix vai logo depois da última done, e a interrompida continua doing" \
  test "$(rows | cut -d'|' -f2,4 | paste -sd ' ')" = "#1|done #9|doing #2|doing #3|todo"
check "com o hotfix em andamento, /implementar sem argumento pega o hotfix" test "$(./scripts/next-task.sh 2>/dev/null)" = 9
./scripts/task-status.sh 9 done >/dev/null
o="$(./scripts/next-task.sh 2>&1; echo "rc=$?")"
check "retomada bloqueada enquanto o hotfix não fechou" \
  bash -c 'grep -q "A task anterior (#9) ainda está aberta: falta o merge ou o /fechar." <<<"$0" && grep -q "rc=1" <<<"$0"' "$o"
jq 'map(if .number == 9 then .state = "closed" else . end)' "$GH_STATE/issues.json" > "$GH_STATE/x" && mv "$GH_STATE/x" "$GH_STATE/issues.json"
check "depois do /fechar do hotfix, retoma a task interrompida (a anterior agora é o hotfix)" test "$(./scripts/next-task.sh 2>/dev/null)" = 2
./scripts/new-issue.sh --existing 3 --after 1 >/dev/null
check "--existing com --after move uma linha que já está no roadmap" \
  test "$(rows | cut -d'|' -f1,2 | paste -sd ' ')" = "1|#1 2|#3 3|#9 4|#2"
check "next-task.sh só usa rotas do repo" only_repo_routes
check "CLAUDE.md e implementar.md descrevem o hotfix (confirmação, wip local, posição, retomada)" \
  bash -c 'grep -q "Hotfix com uma task em andamento" CLAUDE.md && f=.claude/commands/implementar.md && grep -q "Pare e confirme" "$f" && grep -q "wip: <resumo>" "$f" && grep -q "sem push" "$f" && grep -q -- "--existing <N> --after <última done>" "$f" && grep -q "Retomada" "$f"'

echo "task-atual.sh (CA-L1)"
setup atual
cat > "$R" <<'MD'
## Milestones

### M1 — MVP
- **Objetivo:** x

## Issues por milestone

### M1 — MVP

| Ordem | Issue | Título | Status | Spec | PR |
|---|---|---|---|---|---|
| 1 | #1 | [feat] Um | done | — | #9 |
| 2 | #2 | [feat] Dois | todo | — | |
| 3 | #3 | [feat] Três | todo | — | |
| 4 | #4 | [feat] Quatro | todo | — | |
MD
git commit -qam roadmap && git push -q
jq -n '[{number:1,state:"closed"},{number:2,state:"open"},{number:3,state:"open"},{number:4,state:"open"}] | map(. + {labels:[]})' > "$GH_STATE/issues.json"
atual() { ./scripts/task-atual.sh "$@" 2>/dev/null; }
rc() { ./scripts/task-atual.sh "$@" >/dev/null 2>&1; echo $?; }
check "nada encontrado: sai com 3" test "$(rc)" = 3
git switch -qc task/2-dois && echo a > a.txt && git add -A && git commit -qm a && git switch -q main
check "pela única branch task/* à frente da main" test "$(atual)" = "issue=2 branch=task/2-dois pr=- pr_state=- origem=commits"
git switch -qc task/3-tres && echo b > b.txt && git add -A && git commit -qm b && git switch -q main
o="$(./scripts/task-atual.sh 2>/dev/null; echo "rc=$?")"
check "duas branches à frente da main: sai com 2 e lista as candidatas" \
  bash -c 'grep -q "^issue=2 branch=task/2-dois razão=commits à frente da main" <<<"$0" && grep -q "^issue=3 branch=task/3-tres razão=commits à frente da main" <<<"$0" && grep -q "rc=2" <<<"$0"' "$o"
sed -i 's/| 2 | #2 | \[feat\] Dois | todo |/| 2 | #2 | [feat] Dois | doing |/' "$R"
check "a única linha doing do roadmap decide antes dos commits" test "$(atual | sed 's/.*origem=//'):$(atual | cut -d' ' -f1)" = "roadmap:issue=2"
sed -i 's/| 3 | #3 | \[feat\] Três | todo |/| 3 | #3 | [feat] Três | doing |/' "$R"
check "duas linhas doing: sai com 2" test "$(rc)" = 2
git checkout -q -- "$R"
git switch -q task/3-tres
check "a branch atual decide antes do roadmap" test "$(atual)" = "issue=3 branch=task/3-tres pr=- pr_state=- origem=branch"
check "o argumento decide antes de tudo" test "$(atual 2)" = "issue=2 branch=task/2-dois pr=- pr_state=- origem=arg"
git switch -q main
git push -q origin task/2-dois && git branch -qD task/2-dois
check "branch só em origin: usa a remota" test "$(atual 2 | cut -d' ' -f2)" = "branch=task/2-dois"
sha2="$(git rev-parse origin/task/2-dois)"
echo "[{\"number\":11,\"state\":\"open\",\"body\":\"Closes #2\",\"head\":{\"ref\":\"task/2-dois\",\"label\":\"acme:task/2-dois\",\"sha\":\"$sha2\"}}]" > "$GH_STATE/pulls.json"
check "PR aberto: pr e pr_state=open" test "$(atual 2 | cut -d' ' -f3,4)" = "pr=11 pr_state=open"
jq 'map(.state = "closed" | .merged_at = "2026-01-01T00:00:00Z")' "$GH_STATE/pulls.json" > "$GH_STATE/x" && mv "$GH_STATE/x" "$GH_STATE/pulls.json"
check "PR mergeado: pr_state=merged" test "$(atual 2 | cut -d' ' -f3,4)" = "pr=11 pr_state=merged"
jq 'map(del(.merged_at))' "$GH_STATE/pulls.json" > "$GH_STATE/x" && mv "$GH_STATE/x" "$GH_STATE/pulls.json"
check "PR fechado sem merge: pr_state=closed" test "$(atual 2 | cut -d' ' -f3,4)" = "pr=11 pr_state=closed"
o="$(./scripts/task-atual.sh 1 2>&1; echo "rc=$?")"
check "issue fechada: falha explicando" bash -c 'grep -q "A issue #1 está fechada" <<<"$0" && grep -q "rc=1" <<<"$0"' "$o"
check "task-atual.sh só usa rotas do repo" only_repo_routes
cd "$SRC"

echo "/abrir-pr sem número e /revisar local (CA-L2 a CA-L5)"
AP=.claude/commands/abrir-pr.md RV=.claude/commands/revisar.md AG=.claude/agents/revisor.md
check "/abrir-pr resolve pelo task-atual.sh, troca de branch só com a árvore limpa e para nos casos ruins (CA-L2)" \
  bash -c 'for k in "./scripts/task-atual.sh [<N>]" "Saída \`2\` (ambíguo)" "não achei task implementada" "já tem o PR #<P>" "com a árvore limpa" "com a árvore suja, **pare**" "./scripts/open-pr.sh --update <P>" "PR existente #<P>: atualizo"; do grep -qF "$k" "$0" || { echo "$k"; exit 1; }; done' "$AP"
check "/revisar tem os dois modos e a regra de resolução (CA-L3)" \
  bash -c 'for k in "| PR |" "| Local |" "\`local\` → modo local" "sem PR, revisando localmente" "nada para revisar" "git diff origin/main...HEAD"; do grep -qF "$k" "$0" || { echo "$k"; exit 1; }; done' "$RV"
check "revisor no modo local: diff origin/main...HEAD, avisa não commitado, checks n/a, sha7, não posta (CA-L3)" \
  bash -c 'm="$(sed -n "/^## Modo local/,/^## O que verificar/p" "$0")"; grep -q "git diff <base>...HEAD" <<<"$m" && grep -q "git status --porcelain" <<<"$m" && grep -qF "\`ci\` e \`pr-gate\`: n/a (sem PR)" <<<"$m" && grep -q "sha7 revisado" <<<"$m" && grep -q "Não poste nada" <<<"$m" && ! grep -q "/reviews" <<<"$m"' "$AG"
check "revisor aceita PR ou local e mantém COMMENT, nunca editar e nunca APPROVE (CA-L4)" \
  bash -c 'grep -q "\*\*número do PR\*\* (modo PR) \*\*ou\*\* \`local\`" "$0" && sed -n "/^## Modo PR/,/^## Modo local/p" "$0" | grep -q "event=COMMENT" && grep -q "não edita código" "$0" && grep -q "event=APPROVE" "$0" && grep -q "No modo local: postar review" "$0"' "$AG"
check "ciclo com o review local opcional no CLAUDE.md (CA-L5)" \
  bash -c 'grep -qF "`/revisar local` (opcional) → `/abrir-pr`" CLAUDE.md && grep -q "revise localmente" CLAUDE.md'


echo "sync-board.sh com campo de etapa próprio (MangaJP: Status)"
setup stage
cat > scripts/board.conf <<'CONF'
OWNER=acme
PROJECT_NUMBER=7
STAGE_FIELD=Status
STAGE_TODO=Todo
STAGE_DOING="In Progress"
STAGE_REVIEW="In Progress"
STAGE_DONE=Done
CONF
cat > "$GH_STATE/fields.json" <<'JSON'
{"fields":[
  {"id":"F_STATUS","name":"Status","options":[{"id":"O_Todo","name":"Todo"},{"id":"O_InProgress","name":"In Progress"},{"id":"O_Done","name":"Done"}]},
  {"id":"F_ORDEM","name":"Ordem"}]}
JSON
cat > "$R" <<'MD'
# Roadmap

## Issues por milestone

### M2 — Pós-M1

| Ordem | Issue | Título | Status | Spec | PR |
|---|---|---|---|---|---|
| 1 | #10 | [feat] Um | todo | specs/a.md | |
| 2 | #11 | [feat] Dois | doing | specs/a.md | |
| 3 | #12 | [feat] Três | done | specs/a.md | #20 |
MD
jq -n '[10,11,12] | map({number: ., state: (if . == 12 then "closed" else "open" end), labels: []})' > "$GH_STATE/issues.json"
echo '[]' > "$GH_STATE/pulls.json"
export GH_LOCAL=1
./scripts/sync-board.sh >/dev/null
status() { grep -q "item-edit --project-id PVT_1 --id PVTI_$1 --field-id F_STATUS --single-select-option-id O_$2" "$GH_LOG"; }
check "todo → Todo" status 10 Todo
check "doing → In Progress" status 11 InProgress
check "issue fechada → Done" status 12 Done
export GH_LOCAL=0

echo
echo "$pass ok, $fail falha(s)"
[ "$fail" = 0 ]
