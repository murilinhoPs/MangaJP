# Roadmap

Visão das milestones do MangaJP. As tasks vivas ficam só na tabela de [Issues por milestone](#issues-por-milestone), no fim. Fonte: recorte da PRD v1.3 §18 (fora do repo) e o estado do GitHub em 31/10/2026. Detalhe de produto: [`prd.md`](prd.md). Como planejar a próxima fase: [`processo.md`](processo.md#7-planejamento-em-duas-etapas). O plano detalhado de uma milestone, quando existir, mora em `docs/milestones/m<n>.md`, não em `specs/`. M2: [`milestones/m2.md`](milestones/m2.md).

## M0 — Spike

**Objetivo.** Provar o stack (Flutter, dict, deinflect, SM-2) e escolher o OCR default com CER medido, ou documentar o melhor motor + plano.

**Features.** Spike, sem IDs F# de produto: app hello, GT Silent Hill f, bake-off CER (ML Kit / Cloud Vision / manga-ocr), `tools/build_jmdict_sqlite` (`forms` + `sense_pos`), deinflector Yomitan (≥50 vetores), smoke share + crop, suíte SM-2 `engine_id=sm2-jr@1`.

**Saída.** Go/no-go registrado antes da M1. Q-B1 fechada em [ADR-0001](adr/0001-ocr-default-manga-ocr.md) (manga-ocr default; nenhum motor ≤ 10% CER). Q-B3 fechada em [ADR-0002](adr/0002-licenca-gpl-yomitan.md). Medição: [`m0.3-cer-bakeoff.md`](m0.3-cer-bakeoff.md).

**Dependências.** Nenhuma. Decisões de produto do spike já fechadas.

**Tamanho.** P (5–7 dias no recorte antigo).

**Status.** Fechada. Sem milestone no GitHub.

## M1 — MVP

**Objetivo.** O loop diário roda de ponta a ponta no Android: share/galeria → crop ≥1 → OCR → lookup → Caderno de palavras → revisão SM-2 offline.

**Features.** F1, F2, F3, F4, F5, F6–F9, F10, F11, F12, F13–F15, F17, F18, F19, F20, F41–F44.

**Saída.** Share ou galeria produz `/pages/:id` com texto OCR; Salvar / Aprendendo / Conhecido / Ignorar grava o Caderno; Home **Revisar** abre a fila SM-2 offline. ACs Must do recorte antigo (AC-save … AC-remove) verdes.

**Dependências.** Go da M0. iOS ficou de fora ([ADR-0003](adr/0003-ios-plataforma-secundaria.md)).

**Tamanho.** G.

**Status.** Entregue na `main` (loop de estudo). Sem milestone no GitHub. O README da raiz ainda marca `/settings` como stub de tela.

## D — Docs e processo

**Objetivo.** Spec, ADRs, print-rules e tasks moram no GitHub; Notion vira vitrine.

**Features.** Nenhuma F#. Migração D1: [`/docs`](README.md), templates, labels, Project.

**Saída.** [`prd.md`](prd.md) e specs no repo; issue template cria task no Project; PR de comportamento atualiza a spec no mesmo PR.

**Dependências.** Nenhuma de produto.

**Tamanho.** P.

**Status.** Aberta no GitHub — [milestone D](https://github.com/murilinhoPs/MangaJP/milestone/1) (0 issues abertas; [#57](https://github.com/murilinhoPs/MangaJP/issues/57) fechada).

## M2.1 — iOS secundário

**Objetivo.** O app roda no simulador iOS como plataforma secundária, sem bloquear o merge na nuvem quando o Mac está off.

**Features.** F40 (iOS). Prints e PopScope conforme [ADR-0003](adr/0003-ios-plataforma-secundaria.md) e [`qa/print-rules.md`](qa/print-rules.md).

**Saída.** PRs com código de plataforma declaram o comportamento no iOS. Widget do gesto de voltar cobre Captura e Review. Prints iOS: simulador iPhone 17, qualquer resolução. **390×844** (emulador ou janela Linux, pasta `android/`) e Linux 1280×800 continuam obrigatórios na nuvem.

**Dependências.** M1 fechada. Worker Mac do Murilo; enquanto estiver desligado, a fila é a [#54](https://github.com/murilinhoPs/MangaJP/issues/54) e não bloqueia o PR.

**Tamanho.** M.

**Status.** Código e regras de print na `main` (descrição do milestone M2: M2.1 concluída). Sem milestone próprio. Fila Mac/iOS [#54](https://github.com/murilinhoPs/MangaJP/issues/54) ainda aberta.

## M2 — Pós-M1 (v0.9)

**Objetivo.** Shoulds que faltavam depois do MVP: kanji no Caderno, Cloud Vision opcional, e o restante do recorte v0.9.

**Features.** F21 (`/pages` histórico), F22 (bounding boxes), F23 (suspender no Deck), F24 (KANJIDIC2 no lookup), F25 (backup JSON), F26 (Cloud Vision), F45 (`saved_kanji` / aba Kanji).

**Saída.** Kanji salvo aparece na aba Kanji com leituras, significados e traços, fora do SRS ([#58](https://github.com/murilinhoPs/MangaJP/issues/58)). Cloud Vision só existe atrás do toggle ([#59](https://github.com/murilinhoPs/MangaJP/issues/59)). F21 lista `/pages` ([#96](https://github.com/murilinhoPs/MangaJP/issues/96), squash do [#101](https://github.com/murilinhoPs/MangaJP/pull/101)). F22 overlay de boxes ([#97](https://github.com/murilinhoPs/MangaJP/issues/97), squash do [#114](https://github.com/murilinhoPs/MangaJP/pull/114); JPEG/WebP→PNG no confirm [#116](https://github.com/murilinhoPs/MangaJP/issues/116), squash [`797bcf9`](https://github.com/murilinhoPs/MangaJP/commit/797bcf9) do [#120](https://github.com/murilinhoPs/MangaJP/pull/120)). F23 suspender no Deck ([#98](https://github.com/murilinhoPs/MangaJP/issues/98), squash do [#112](https://github.com/murilinhoPs/MangaJP/pull/112)). F25 backup JSON ([#99](https://github.com/murilinhoPs/MangaJP/issues/99), squash [`1990912`](https://github.com/murilinhoPs/MangaJP/commit/1990912) do [#118](https://github.com/murilinhoPs/MangaJP/pull/118); follow-up export desktop [#126](https://github.com/murilinhoPs/MangaJP/issues/126), squash [`473bcc2`](https://github.com/murilinhoPs/MangaJP/commit/473bcc2) do [#130](https://github.com/murilinhoPs/MangaJP/pull/130)).

**Dependências.** Spec de kanji da [#58](https://github.com/murilinhoPs/MangaJP/issues/58) fechada antes da implementação. Q-N3 (orçamento Cloud Vision) aberta. Fila Mac [#54](https://github.com/murilinhoPs/MangaJP/issues/54) para prints iOS/macOS.

**Tamanho.** G.

**Status.** Aberta — [milestone M2](https://github.com/murilinhoPs/MangaJP/milestone/2). [#58](https://github.com/murilinhoPs/MangaJP/issues/58) fechada; [#59](https://github.com/murilinhoPs/MangaJP/issues/59) aberta; [#99](https://github.com/murilinhoPs/MangaJP/issues/99) fechada. Plano: [`milestones/m2.md`](milestones/m2.md). Spec F26: [`specs/cloud-vision.md`](specs/cloud-vision.md). Spec F25: [`specs/backup.md`](specs/backup.md).

## M2b — Kanji no SRS

**Objetivo.** Kanji salvo no Caderno (F45) pode virar card SRS (`kind = kanji`), sem misturar com o Deck de vocab.

**Features.** F38 (flashcards de kanji a partir de `saved_kanji`).

**Saída.** Um kanji salvo gera no máximo um card `kind = kanji` e entra na fila SM-2. Vocab e kanji continuam listas distintas.

**Dependências.** M2: schema 9 / `saved_kanji`, F23 (suspender no Deck), F25 (backup JSON inclui `saved_kanji`).

**Tamanho.** M.

**Status.** Proposta em revisão (Murilo, 2026-11-03). **Não abrir issues** antes do ok do dono do projeto. Sem milestone no GitHub. **M2.5** continua sendo só o id da [#97](https://github.com/murilinhoPs/MangaJP/issues/97) (F22 overlay).

## M3 — v1

**Objetivo.** Fechar a v1 com melhorias de OCR/manga, export do Caderno e os Could que sobrarem, sem virar reader nem loja pública.

**Features.** F27 (furigana, se o engine der boxes), F33 (web experimental), F34 (tokenização Could), F46 (export Caderno Markdown/CSV). Opcionais: F31 (Anki), F32 / Q-N4 (sync), polish de UI do KANJIDIC2.

**Saída.** Export do Caderno gera Markdown ou CSV. Web experimental sobe sem substituir o app. Tokenização e Anki só entram se a decisão Could virar Should.

**Dependências.** M2. Q-N3 e Q-N4 continuam abertas. F38 mora no milestone [M2b](#m2b--kanji-no-srs), não neste.

**Tamanho.** G.

**Status.** Não existe milestone no GitHub. Não abrir issues desta fase enquanto a M2 for a atual.

## Issues por milestone

Só as issues que os comandos do processo ([`CLAUDE.md`](../CLAUDE.md)) precisam ordenar: a tabela é lida pelos scripts (`next-task.sh`, `task-status.sh`, `open-pr.sh`, `sync-board.sh`), então mantenha o cabeçalho e as colunas. Status: `todo` · `doing` · `done`; a ordem das linhas é a ordem de execução. Mexa nela pelos scripts (`new-issue.sh`, `task-status.sh`), nunca arrastando no board. Issues antigas, já fechadas, não voltam para cá; o histórico delas continua na prosa de cada milestone acima. O backlog sem linha (follow-ups `prio:low`, #128, #143) entra aqui no próximo `/planejar`.

### M2 — Pós-M1: iOS, kanji e Cloud OCR

| Ordem | Issue | Título | Status | Spec | PR |
|---|---|---|---|---|---|
| 1 | #168 | Dicionário: nomes próprios com JMnedict (fallback do lookup) | doing | specs/dicionario.md | #177 |
