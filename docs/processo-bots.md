# Versão com bots

Proposta de como o MangaJP adota o processo do docs-lite-template com os comandos executados pelos bots (papéis de [`processo.md` §5](processo.md#5-papéis-time-de-bots)). Registro da análise original; o manual dos bots, já em forma de instrução, é o [`AGENTS.md`](../AGENTS.md).

Dá para fazer sem reescrever o processo. Os comandos do template viram o manual de cada bot, e o MangaJP já tem os papéis definidos (processo.md §5). O que falta é a parte mecânica do template: CLAUDE.md/AGENTS.md, .claude/, scripts/, docs/preparo.md e a mini-entrevista.

## Papéis

- helm (PM): /preparar, /planejar [M<n>], /fechar, orquestra o /ciclo. Escreve em roadmap, milestones e issues. Espera o usuário no plano ("pode seguir") e nas perguntas.
- draft: spec, ADR e PRD quando o helm pede. Escreve em docs/. Espera em ADR Proposta.
- dash: /implementar e /corrigir. Escreve só na branch da task. Espera em dúvida bloqueante.
- critique: /revisar, com contexto limpo e só leitura. Escreve só o review e devolve Pergunta.
- tester: /qa. Escreve só na branch pr-assets e devolve Perguntas em aberto.
- radar: /abrir-pr, checks e gate. Escreve o corpo do PR. Espera em "Posso abrir o PR?", e o merge é do usuário.
- motif: tasks type:design, design e prints. Espera em decisão visual.

## Regras

- Um escritor por vez na branch. O campo "Dono" do Project mostra quem está com ela, e a passagem de bastão é um comentário na issue com head, o que fez, o que falta e as perguntas.
- Quem pergunta é o helm. Ele junta as perguntas dos outros, no máximo 4 por rodada, com gatilho concreto, e registra cada resposta em spec, ADR, > Pendente: ou "Decisões do planejamento".
- Quatro decisões humanas: plano, perguntas, "Posso abrir o PR?" e merge travado no head.
- Gate determinístico com pr-gate + ci. O radar lê os checks e monta merge.sh <pr> <head>.
- Runtime em camadas: primeiro subagentes do Claude Code, local ou na nuvem, e depois o squad-agents como painel (estilo Grok Bot/OpenBot).

## Fases

1. Infra do template por patch, nunca --aplicar, mantendo as filas #54/#93, print-rules, gen_telas e cloud-agent-install. Decisões: layout de prints, roadmap com tabela de issues, nomes M2.1/M2b/D e preparo.md retroativo.
2. Bots em .claude/agents/<bot>.md, com critique e tester reaproveitando revisor e qa, /ciclo orquestrado pelo helm e processo.md virando resumo.
3. Rodar uma task real na nuvem e só depois ligar o painel.

## Limites

QA de Mac/iOS fica fora da nuvem, e o sync-board precisa do escopo gh project.
