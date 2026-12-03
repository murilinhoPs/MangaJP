# Palavras / Caderno

Rotas: `/notebook`, `/notebook/word/:id`. Kanji (`/notebook/kanji/:char`, aba Kanji) — [kanji](kanji.md). Nav: Caderno. Deck é outra tela — [flashcards](flashcards.md) (Q-N6).

## Objetivo

Toda ação explícita grava a palavra no Caderno, com ou sem flashcard. Nada some sem **Remover do Caderno**. Somente consulta (sem edição de texto/notas).

## Comportamento

**Estados (F10):** `saved` | `learning` | `known` | `ignored`. Sem row = `unknown` (não persistir `unknown`). `first_saved_at` + `first_seen_crop_id`. Índice `(state, first_saved_at)`.

**Ações na sheet (F12 / F42):**

| Ação | `word_states` | Flashcard |
| --- | --- | --- |
| Abrir lookup sem ação | nada | — |
| **Salvar** | `saved`; se já há estado, **não muda** (nunca rebaixa) | inalterado |
| **Aprendendo** | `learning` | cria `phase = new` ou reativa (`suspend_reason = null`) **sem** reset SRS |
| **Conhecido** | `known` | card ativo → `suspend_reason = 'known'` |
| **Ignorar** | `ignored` | card ativo → `suspend_reason = 'ignored'` |
| Deletar card | volta a `saved` | hard delete CASCADE (SRS + logs). Palavra e nota ficam |
| **Remover do Caderno** | delete `words` (CASCADE) → `unknown` | confirmação dupla se houver card |

Qualquer ação na sheet faz upsert em `words` + ocorrência em `crop_words`. Frase do Caderno = `ocr_text` do recorte da primeira ocorrência. Se a página de origem foi excluída com **Não** (#133), a frase fica em `words.context_sentence` e o detalhe (e a revisão) mostram esse texto quando não há mais recorte.

**Lista (F41):** todas as palavras com `word_state`, mais recentes primeiro (`first_saved_at`). Busca por palavra, leitura e nota. Filtros por estado e por tag. Mostra frase e página de origem. NF11: abrir/buscar/filtrar 5.000 palavras < 100 ms.

**Tags (Q-N7):** slug de `pages.title` sem sufixo de capítulo (`Silent Hill f #4-1` → `silent-hill-f`). Calculada na consulta; sem edição manual; página sem título não gera tag. Filtro **não** usa `flashcards.tags_json`.

**F43:** exibe `user_note` (custom) e contexto; sem edição de texto.

**F44:** detalhe — entrada completa, frase do balão, miniatura do recorte + link da página, nota, estado. Ações: mudar estado, **Aprender** (cria card), remover do Caderno.

**F45 Should / M2:** spec em [kanji](kanji.md). Salvar kanji (`saved_kanji`); aba Kanji. Sem nota. Sem card. F24 e F45 entram no mesmo PR da [#58](https://github.com/murilinhoPs/MangaJP/issues/58).

**F46 Could:** export Markdown ou CSV. Distinto do backup JSON (F25) — [backup](backup.md).

## Detalhe da palavra: remover e Jisho (#152)

> Implementado na [#152](https://github.com/murilinhoPs/MangaJP/issues/152).

Ordem do detalhe: palavra, leitura, estado, glosa e nota (se houver), frase, linha de links, ações de estudo, linha de remover.

**Linha de remover:** **Remover card** e **Remover do Caderno**, nessa ordem, centralizados, lado a lado (`Wrap`, 8 px entre eles e entre linhas). Sem largura suficiente (fonte grande, tela estreita), o segundo desce; nenhum texto é cortado. Cor `danger`, alvo mínimo 44 px. Visibilidade, diálogos e efeitos não mudam.

**Linha de links:** **Ver página** e **Ver no Jisho**, nessa ordem, alinhados à esquerda, mesmo estilo (`TextButton`, `text2`), em `Wrap`. Sem página de origem, aparece só **Ver no Jisho**. Ele existe em todos os estados e não depende de card, frase ou dicionário.

**Ver no Jisho:**

- URL: `https://jisho.org/search/<lema>`, lema sem seletores de variação (`stripVariationSelectors`), como um único segmento codificado (`Uri`, sem concatenar texto).
- Android e iOS: navegador dentro do app (`url_launcher`, `LaunchMode.inAppBrowserView`: Custom Tabs / Safari View), com o fechar do próprio sistema. Fechar volta ao mesmo detalhe.
- macOS e Linux: navegador padrão (`LaunchMode.externalApplication`).
- Falha ao abrir (retorno `false` ou exceção): SnackBar «Não foi possível abrir o Jisho.»; a tela continua utilizável.
- Sem internet: o navegador mostra o próprio erro. O app não testa a conexão.
- Privacidade: só o termo vai na URL, e só no toque. Nada de frase, nota ou imagem; nada é carregado antes. Ver no Jisho não grava nada nem muda estado.

## Critérios de aceite

- **AC-save:** Salvar grava `words` + `word_states = saved` + `crop_words`, sem card; salvar de novo é no-op e nunca rebaixa.
- **AC-notebook:** lista toda palavra com estado, mais recentes primeiro; busca e filtro por estado < 100 ms com 5.000 palavras.
- **AC-note:** `user_note` custom no detalhe e no verso do card; sem edição no Caderno.
- **AC-promote:** Aprender a partir do Caderno cria o card sem duplicar.
- **AC-remove:** remover do Caderno apaga palavra, ocorrências e card, após confirmação.
- **AC-known:** Conhecido grava `suspend_reason = 'known'` e tira o card da fila; a palavra continua no Caderno.
- **AC-remove-layout** (#152): em 390×844 com fonte padrão, os dois «Remover» ficam na mesma linha; com texto a 200% quebram sem overflow nem corte; alvo ≥ 44 px.
- **AC-jisho-word** (#152): em `高い`, **Ver no Jisho** abre `https://jisho.org/search/%E9%AB%98%E3%81%84`, com ou sem página de origem.
- **AC-jisho-open** (#152): Android/iOS abrem dentro do app e fechar volta ao mesmo detalhe; macOS/Linux abrem o navegador padrão.
- **AC-jisho-fail** (#152): falha ao abrir mostra o SnackBar e não altera dados.
- **AC-delete:** deletar card remove card, SRS e logs; a palavra volta a `saved` e continua no Caderno. Confirmação na UI.

> Pendente: copy dos diálogos de Remover card / Remover do Caderno.
