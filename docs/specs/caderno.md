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

## Adicionar sem print (#139)

> Implementado na [#139](https://github.com/murilinhoPs/MangaJP/issues/139).

Digitar uma palavra ou um kanji, consultar o JMdict / KANJIDIC2 offline e salvar, sem página, recorte ou OCR.

1. Caderno → botão **Adicionar** → tela de busca com campo de texto.
2. Digitar em japonês (kanji ou kana). A busca roda offline.
3. Resultados:
   - **Palavra:** forma exata; se não houver, deinflexão (`食べた` → 食べる, como F7). Homógrafos em lista, ordem por prioridade JMdict.
   - **Kanji:** se o texto tiver kanji, cada um aparece numa seção "Kanji"; tocar abre a ficha atual.
4. Tocar na palavra abre o lookup atual: Salvar / Aprendendo / Conhecido / Ignorar.
5. Salvar kanji usa a ficha atual (`origin_page_id = null`).

Não há segmentação de frase: o campo é para um termo.

- Buscar ou abrir resultado não grava nada.
- Ações iguais às do balão (`caderno.md`): Salvar nunca rebaixa; Aprendendo cria no máximo 1 card.
- Palavra já salva: mostra o estado atual; não duplica. Se depois aparecer num balão, ganha o vínculo com o recorte e passa a ter frase e página.
- Palavra manual não cria linha em `crop_words`, `crops` nem `pages`.
- Sem resultado: "Nenhuma entrada no dicionário." + **Criar entrada custom**. Nota obrigatória; mesma deduplicação de hoje (`lemma_key`, notas somadas).
- Campo vazio: dica "Digite uma palavra ou um kanji em japonês."
- Dicionário indisponível: mensagem em português, sem crash e sem oferecer custom.
- Palavra sem página, no Caderno: sem miniatura, sem "Ver página", sem tag. "Ver no Jisho" continua. O bloco Frase só some quando não há frase (nem de recorte, nem em `words.context_sentence`).
- Card: frente = palavra; verso = leitura, até 3 glosses, nota e a frase, quando houver. Origem manual ou falta de página não escondem uma frase existente (#133, ou palavra vinculada depois a um balão).
- Backup: palavra manual entra como as outras. Pela estrutura atual não precisa de migração.

- A entrada fica no Caderno (botão **Adicionar** nas abas Palavras e Kanji); a Home continua com Revisar como única ação principal.
- Entrada custom: a leitura fica igual ao texto digitado; sem campo de leitura nesta entrega.
- Termo sem página não ganha selo «manual» nem campo de frase de exemplo.
- Kanji salvo assim não entra na revisão (F38 à parte). Palavra de um kanji só, com Aprendendo, entra na revisão normalmente.

Fora desta entrega: busca por romaji ou por significado, frase inteira, escrita à mão, importar lista, editar nota depois (Caderno é consulta), cards de kanji (F38).

Verificação: teste de repositório (salvar sem recorte, duplicata, custom, backup ida e volta); widget nos dois tamanhos; prints conforme [`print-rules.md`](../qa/print-rules.md).

## Nomes próprios (#168)

> Aprovado em 2026-12-08; ainda não implementado. Busca e ficha: [dicionario](dicionario.md#nomes-próprios-jmnedict-168).

- Nome do JMnedict pode ser **salvo** para consulta: `word_states = saved`, sem card.
- Gravação: `words.id = name:<seq do JMnedict>`, `words.seq = -<seq>` (negativo, não colide com o JMdict), `lemma` = escrita como está no mangá (nome em kana fica em kana, ex.: `ことゆき`, sem trocar por um kanji do dicionário), `reading` = leitura da entrada escolhida. Salvar de novo não duplica.
- Sem migração Drift: o schema continua **11**. O backup leva a palavra como as outras ([backup](backup.md)).
- Detalhe: nome, leitura, rótulo «nome próprio» e tipo, frase e página quando houver, **Ver no Jisho** e **Remover do Caderno**. Sem **Aprender** nem mudança de estado.
- Sem o arquivo do JMnedict, o detalhe mostra o que está gravado (nome e leitura) e o rótulo, sem o tipo.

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
- **AC-manual-entry** (#139): **Adicionar** no Caderno abre a busca em 390×844 e 1280×800.
- **AC-manual-word** (#139): `猫` mostra a entrada; Salvar grava `words` + estado `saved`, sem `crop_words`.
- **AC-manual-deinflect** (#139): `食べた` oferece 食べる.
- **AC-manual-kanji** (#139): `先` permite abrir a ficha e salvar o kanji com `origin_page_id = null`.
- **AC-manual-dup** (#139): salvar de novo não duplica nem rebaixa.
- **AC-manual-custom** (#139): sem resultado, custom só salva com nota não vazia.
- **AC-manual-nopage** (#139): detalhe e verso do card sem página e sem frase não mostram bloco vazio nem erro.
- **AC-manual-context** (#139): palavra com frase (preservada ao apagar a página, #133, ou ganha ao ser vinculada a um balão) continua mostrando a frase no detalhe e no verso, inclusive depois de exportar e restaurar o backup.
- **AC-manual-offline** (#139): nenhuma chamada de rede.
- **AC-delete:** deletar card remove card, SRS e logs; a palavra volta a `saved` e continua no Caderno. Confirmação na UI.
- **AC-name-save** (#168): salvar um nome grava `words` + estado `saved`, sem card; salvar de novo não duplica; `ことゆき` salvo continua `ことゆき` no Caderno.
- **AC-name-backup** (#168): exportar e restaurar mantém o nome salvo, sem card.

> Pendente: copy dos diálogos de Remover card / Remover do Caderno.
