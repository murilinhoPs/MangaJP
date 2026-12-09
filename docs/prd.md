# PRD curto — MangaJP Study

Ferramenta pessoal para estudar japonês via manga. Flutter only. Single-user (Murilo).

Versão viva deste recorte: **v1.3**. Atualizado **2026-12-03** (ranking Etapa 2 e toque em pontuação, [#160](https://github.com/murilinhoPs/MangaJP/pull/160) / [#161](https://github.com/murilinhoPs/MangaJP/pull/161)). Origem: snapshot 2026-10-14c. Cortes seguintes: git tag `prd-vX.Y`. Texto completo do PRD não mora no repo. Milestones: [`roadmap.md`](roadmap.md).

2026-12-03 — Dicionário: ranking da Etapa 2 (#160) ordena POS → vizinho → `priority` → `uk` / forma exata / leitura; `こと` gramatical entra por termo só de toque. Toque em pontuação vai ao kana/kanji mais perto à direita, senão à esquerda (#161). Spec: [dicionario](specs/dicionario.md).
2026-11-29 — Linux: Cancel no keyring do GNOME não mata o processo e não cai no timeout de 400 ms; Ajustes › OCR mostra «Armazenamento seguro indisponível. Tente de novo.» (`locked`). Hang (plugin que não devolve) continua «Armazenamento seguro demorou para responder…». Reabrir Ajustes ou **Tentar de novo** re-sonda o keyring. Salvar a chave mostra SnackBar «Chave salva.». Spec: [settings](specs/settings.md), [cloud-vision](specs/cloud-vision.md).
2026-11-28 — Linux: Cancel no keyring do GNOME não mata o processo. Android: share `content://` sem permissão de URI não crasha; Captura mostra «Não foi possível abrir a imagem compartilhada. Sem permissão para acessar o arquivo.». Desktop: export JSON só conta sucesso depois de o arquivo no disco bater; Linux/Windows escrevem sidecar + rename (falha preserva o dest); macOS reescreve in-place no path do picker (falha no meio deixa o arquivo truncado). Spec: [settings](specs/settings.md), [captura](specs/captura.md), [backup](specs/backup.md), [cloud-vision](specs/cloud-vision.md).
2026-11-26 — Confirm da captura converte JPEG/WebP pra PNG (`encodePagePng`, `bakeOrientation`, via `compute`); PNG de entrada sem re-encode; `sha256` de dedupe nos bytes recebidos. Leitor dimensiona pelos magic bytes (PNG / JPEG EXIF 5–8 / WebP VP8/VP8L/VP8X), sem decode da imagem inteira. Sem migração (schema 10). Spec: [captura](specs/captura.md), [leitor](specs/leitor.md).
2026-11-25 — F25: backup JSON do Caderno + SRS em Ajustes › Backup (`format_version` 2, `schema_version` 10; sem migração Drift). Q6/Q7 fechadas no default implementado: um arquivo JSON com `format_version`/`schema_version`; restore **substitui** depois de confirmação. Spec: [backup](specs/backup.md).
2026-11-18 — F22: boxes do OCR sobre a imagem da página (schema Drift 10: `pages.image_path`, `crops.ocr_blocks_json`); lookup inline no mobile, drawer no desktop. Spec: [leitor](specs/leitor.md), [ocr](specs/ocr.md).

## Visão

> “Compartilhei o screenshot do Silent Hill f → confirmei o balão → salvei o vocab → revisei no metrô sem internet.”

Share/galeria → crop de balão → OCR → lookup com deinflexão → Caderno → flashcard SM-2 offline. Sem Anki no fluxo diário.

## Público

Murilo. Estuda com manga (ex.: 《サイレントヒルf》 no Comic Walker). Quer captura rápida, OCR bom o suficiente, SRS offline.

## Não-objetivos (v1)

- Marketplace, multi-usuário, social.
- Reader tipo Mokuro (volume HTML).
- Scraping / integração automática do Comic Walker (só screenshot/upload do usuário).
- TTS, grammar parsing, pitch accent.
- Sync em nuvem obrigatório (API de review é opcional / Q-N4).
- FSRS como algoritmo primário.
- Learning steps Anki-like (1 min / 10 min).
- Flashcards de kanji fora do recorte v1 imediato: salvar kanji no Caderno = Should F45/M2, fora do SRS. F38 (cards `kind = kanji`) sai do Won't e ganha o milestone [M2b](roadmap.md#m2b--kanji-no-srs) entre M2 e M3; proposta em revisão.
- Edição de texto ou notas no Caderno (somente consulta).
- iOS App Store / Play Store públicos (sideload / debug OK). iOS entra na M2.1 — [ADR-0003](adr/0003-ios-plataforma-secundaria.md).
- LLM para gloss PT (gloss EN + `user_note` PT — Q-N2).

## Escopo MoSCoW

Must, Should, Could, Won't do PRD. Spec por feature:

| Área | Spec | Must | Should / Could / Won't |
| --- | --- | --- | --- |
| Captura | [captura](specs/captura.md) | F1 galeria, F2 share Android | F28 câmera Could |
| Recorte | [recorte](specs/recorte.md) | F3 crop ≥1, F19 imagens | — |
| OCR | [ocr](specs/ocr.md), [cloud-vision](specs/cloud-vision.md) | F4 manga-ocr, F5 texto editável | F22 overlay de boxes + lookup inline, F26 Cloud, F27 furigana Should; F29 outros motores Could |
| Dicionário | [dicionario](specs/dicionario.md) | F6–F9 lookup | F24 KANJIDIC2 Should; F34 segmentação Should ([#142](https://github.com/murilinhoPs/MangaJP/issues/142), [ADR-0006](adr/0006-segmentador-mecab.md)); nomes próprios com JMnedict ([#168](https://github.com/murilinhoPs/MangaJP/issues/168)) |
| Palavras / Caderno | [caderno](specs/caderno.md) | F10, F12, F41–F44 | F45 kanji Should/M2; F46 export Could |
| Flashcards | [flashcards](specs/flashcards.md) | F11 CRUD vocab | F23 suspender Should; F38 kanji cards ([M2b](roadmap.md#m2b--kanji-no-srs), proposta) |
| Revisão | [revisao](specs/revisao.md) | F13–F15, F18, F20 | F30 reading na frente Could; F39 steps Won't |
| Home / nav | [home](specs/home.md) | F17 shell | — |
| Galeria | [galeria](specs/galeria.md) | F1 + entrada F21 | — |
| Leitor | [leitor](specs/leitor.md) | `/pages/:id` pós-OCR; F21 lista `/pages` | — |
| Ajustes | [settings](specs/settings.md), [backup](specs/backup.md) | destino F17, F18 offline | F25 backup Should; F31 Anki Could |

Won't de produto: F35 contas, F36 scraping, F37 multi-deck sharing, F40 iOS só na M2.1.

## Jornadas

1. **Share → estudo** — share abre [`/capture`](specs/captura.md) (sem Home) → ≥1 crop → OCR auto → [`/pages/:id`](specs/leitor.md) → tap → Salvar / Aprendendo / Conhecido / Ignorar ([caderno](specs/caderno.md)).
2. **Revisão offline** — Home **Revisar** → fila due → Again/Hard/Good/Easy → resumo ([revisao](specs/revisao.md)).
3. **Releitura** — página recente: imagem + overlay de boxes (F22) ou cards de texto se não houver `pages.image_path`; tap na box ou no texto abre lookup; crops + `word_state`; promover, known, novos crops.
4. **Caderno** — lista, busca, filtros; detalhe read-only; Aprender / remover.
5. **Backup (Should)** — Ajustes › Backup; um JSON (`format_version` / `schema_version`); restore substitui Caderno + SRS + `saved_kanji` depois de confirmação ([backup](specs/backup.md)). Sync HTTP é Could (Q-N4). Zip de imagens e export SQLite ficam fora desta entrega (Q6).

O4: ≤ 2 taps in-app share → texto OCR (confirm/nav contam; drag/pinch do crop não).

## Stack fechada

- Flutter only (não CLJS). Android first. iOS = M2.1. Web = experimental (F33).
- Feature-first + MVVM + Riverpod codegen + go_router + Drift.
- Domain SRS + deinflect em Dart puro (sem Flutter).
- OCR default **manga-ocr** — [ADR-0001](adr/0001-ocr-default-manga-ocr.md). ML Kit fora do app. Cloud Vision = F26/M2.
- Dict: `jmdict.sqlite` próprio (`entries` / `forms` / `sense_pos` / `kanji`).
- Deinflexão: transforms Yomitan. App **GPL** — [ADR-0002](adr/0002-licenca-gpl-yomitan.md).
- SRS: `engine_id = sm2-jr@1` (porta `sm2.clj`). Onde o PRD e o Clojure divergirem, **`sm2.clj` vence**.
- Nav: Design System — [ADR-0004](adr/0004-nav-design-system.md).
- Persistência local-first. Imagens não sobem à cloud salvo toggle Cloud OCR.
- Bundle ID / `applicationId`: **`dev.murilinhops.mangajp`** em todas as plataformas — Android, iOS, macOS, Linux (Murilo, 22/10). Linux alinhado no [#66](https://github.com/murilinhoPs/MangaJP/pull/66), com migração da pasta de dados antiga.

## Prints e QA (2026-10-22)

Fonte detalhada: [`docs/qa/print-rules.md`](qa/print-rules.md).

1. **iOS** — prints do simulador **iPhone 17**, qualquer resolução. Obrigatórios na nuvem: **390×844** (emulador ou janela Linux, pasta `android/`) retrato e Linux desktop **1280×800** (sem moldura nem title bar). [ADR-0003](adr/0003-ios-plataforma-secundaria.md) aponta pra essa regra.
2. **Edição** — print sem edição, salvo esconder dado sensível, **declarado no PR** com motivo. Padrão: borrar ou cobrir (mantém 390×844 / 1280×800). Recortar é exceção e só sai do tamanho padrão se o PR declarar **e** a linha do `print_sizes.txt` tiver `recorte` ou `recorte=<motivo>`; sem o token, `telas.md` marca **fora da regra**. `print_sizes.txt` registra o sha256 do arquivo **final**.
3. **Bundle ID** — `dev.murilinhops.mangajp` em todas as plataformas (Android, iOS, macOS, Linux). Linux alinhado no [#66](https://github.com/murilinhoPs/MangaJP/pull/66), com migração da pasta de dados antiga.

## Questões abertas (não-bloqueantes)

- Q-N3 — orçamento Cloud Vision (USD/mês).
- Q-N4 — backend japanese-reader para sync.

Bloqueantes: nenhuma. Q-B1 e Q-B3 fechadas.
