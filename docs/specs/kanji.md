# Kanji / Caderno

Rotas: `/notebook` (aba Kanji), `/notebook/kanji/:char` (M2). O `:char` é o `literal` normalizado, URL-encoded (go_router decodifica). Specs ligadas: [caderno](caderno.md) (F41–F44), [dicionario](dicionario.md) (lookup), [flashcards](flashcards.md) (F38: [M2b](../roadmap.md#m2b--kanji-no-srs)). F24 e F45 saíram no [#88](https://github.com/murilinhoPs/MangaJP/pull/88) (head `99aaeee`, squash `70d150d`), que fechou a [#58](https://github.com/murilinhoPs/MangaJP/issues/58).

## Objetivo

Mostrar o kanji sozinho (leituras, significados, traços) a partir do KANJIDIC2, permitir **Salvar kanji** no Caderno e consultar a lista depois. Fora do SRS.

## Comportamento

### Fonte — KANJIDIC2 (F24)

O lookup de kanji lê a tabela `kanji` do `jmdict.sqlite` local, a mesma base read-only do JMdict (PRD: `entries` / `forms` / `sense_pos` / `kanji`). A linha traz on/kun, significados e traços.

O dado entra no app no bake: `python3 tools/build_jmdict_sqlite/build_jmdict_sqlite.py --output assets/dict/jmdict.sqlite --with-kanji`. `--with-kanji` baixa o [KANJIDIC2](http://ftp.edrdg.org/pub/Nihongo/kanjidic2.xml.gz) e preenche `kanji`. Sem a flag a tabela existe vazia, com o mesmo schema. O sqlite completo é gitignored; o app o carrega como asset. NF4: download once.

Colunas da tabela de lookup (não confundir com `saved_kanji`): `character`, `readings_json`, `meanings_json`, `stroke_count`, `freq`. Detalhe em [`tools/build_jmdict_sqlite/README.md`](../../tools/build_jmdict_sqlite/README.md).

Licença: KANJIDIC2 é © EDRDG, [CC BY-SA 4.0](https://www.edrdg.org/wiki/index.php/KANJIDIC_Project). Atribuição na seção Sobre / Fontes **dentro de `/settings`** (sem rota nova, NF8) — [settings](settings.md).

Tamanho (medido 2026-11-03 no arquivo do EDRDG, `http://ftp.edrdg.org/pub/Nihongo/kanjidic2.xml.gz`): **1 488 578 bytes** gzip (`Content-Length` / arquivo baixado) e **15 641 823 bytes** XML descomprimido (gunzip local). Não é um asset separado: vai para dentro de `assets/dict/jmdict.sqlite`. Bake completo no mesmo dia (`tools/build_jmdict_sqlite/build_jmdict_sqlite.py`, JMdict_e 219 012 entradas):

- sem `--with-kanji`: **108 797 952 bytes** (103,76 MiB), tabela `kanji` vazia
- com `--with-kanji` (13 108 linhas KANJIDIC2): **110 080 000 bytes** (104,98 MiB)
- acréscimo só da tabela `kanji`: **1 282 048 bytes** (1,22 MiB) — bake do [#88](https://github.com/murilinhoPs/MangaJP/pull/88)

JMdict_e.gz no mesmo host: 10 592 677 bytes. Detalhe do bake em [`tools/build_jmdict_sqlite/README.md`](../../tools/build_jmdict_sqlite/README.md).

**F24** no lookup ou no detalhe da palavra no Caderno: tocar num kanji **na ficha da palavra** abre a **ficha do kanji**, com on/kun, significados e traços. Sem flashcard de kanji.

A ficha abre no navigator raiz (`useRootNavigator`), para o scrim cobrir a barra da página (Editar / título / +). **Salvar kanji** fica fixo embaixo; on, kun, significados e traços rolam acima. No wide a ficha usa 45% da altura (phone continua em 50%), para os significados caberem em contraste cheio acima do fade e os traços ficarem abaixo da dobra em 1280×800. Quando há mais conteúdo abaixo, uma sombra/fade na borda do scroll indica que dá para rolar.

Se o caractere não tem linha na tabela `kanji` (bake sem `--with-kanji`, ou kanji fora do KANJIDIC2): a ficha ainda abre; on/kun, significados e traços do KANJIDIC2 ficam omitidos (a ficha **não** mostra «sem dados do dicionário»); **Salvar kanji** continua disponível. Na aba Kanji e no detalhe `/notebook/kanji/:char` o mesmo caso mostra «sem dados do dicionário». Teste com o fixture da tool sem linhas de kanji.

### Ação Salvar kanji (F45)

Na ficha do kanji, botão **Salvar kanji**, no mesmo padrão do **Salvar** de palavras. A ação grava em `saved_kanji` e **não** cria flashcard, **não** altera `word_states` e **não** cria `words`. O atalho de teclado **S** existe nos dois layouts; o hint «S» no botão **só** aparece no layout largo (largura ≥ 900, `ShellLayout.isWide`).

Salvar o mesmo `literal` de novo é no-op. A identidade é o `literal` normalizado (abaixo). Não rebaixa e não duplica a linha.

### Modelo `saved_kanji`

Tabela Drift própria, com migração, distinta de `word_states` e de `words`. Palavra salva e kanji salvo são listas diferentes no Caderno. Não há card `kind = kanji` nesta entrega (F38 sai do Won't: [M2b](../roadmap.md#m2b--kanji-no-srs), proposta em revisão). Sem `user_note` no kanji (F45; Caderno de palavras também não edita nota).

Colunas:

| Coluna | Regra |
| --- | --- |
| `literal` | `TEXT` PK, já normalizado (único). Normalizar **antes de salvar e de comparar**: remover seletores de variação IVS U+E0100–U+E01EF e VS1–VS16 U+FE00–U+FE0F (o mesmo recorte de `stripVariationSelectors` em [`lib/core/utils/graphemes.dart`](../../lib/core/utils/graphemes.dart)). |
| `saved_at` | `DATETIME NOT NULL`. Data em que foi salvo. Um segundo save do mesmo `literal` **não** altera `saved_at` nem `origin_page_id`. |
| `origin_page_id` | `TEXT NULL REFERENCES pages(id) ON DELETE SET NULL`. Página de origem, opcional. Apagar a página **não** apaga o kanji: `origin_page_id` vira `null`. |

Índice em `saved_at`. `schemaVersion` Drift **9** (`saved_kanji`), migração 8 → 9.

F25 / [#118](https://github.com/murilinhoPs/MangaJP/pull/118): o backup JSON inclui as linhas de `saved_kanji`. Restore substitui a tabela; `origin_page_id` órfão vira `null`; literal inválido é pulado — [backup](backup.md).

O mesmo kanji com e sem IVS/VS colapsa no `literal` sem seletor. `叱` (U+53F1) e `𠮟` (U+20B9F) **continuam distintas**: o strip não as normaliza uma na outra, e cada uma é a sua própria linha em `saved_kanji`. A rota `/notebook/kanji/:char` usa esse `literal`. O `literal` é rejeitado se não sobrar exatamente 1 code point depois do strip. A consulta em `kanji.character` e o parâmetro da rota também passam pelo strip.

### Aba Kanji no Caderno (F45)

O Caderno ganha a aba **Kanji** ao lado da lista de palavras. Lista: mais recentes primeiro (`saved_at`). Busca por kanji, leitura ou significado. **Sem filtros** nesta entrega. Leitura e significado vêm da tabela `kanji` em `jmdict.sqlite`; com a tabela vazia, a busca só acha pelo literal.

Cada linha / o detalhe `/notebook/kanji/:char` mostra: kanji grande, leituras **on** e **kun**, significados, número de traços, e as **palavras do Caderno** que usam aquele `literal`. A **lista** da aba Kanji filtra por `lemma` (`stripVariationSelectors(word.lemma)`). O **detalhe** filtra por `lemma_key` (`LIKE`). Sem linha na tabela `kanji`, a lista e o detalhe mostram «sem dados do dicionário» no lugar de on/kun, significados e traços. Somente leitura (Caderno = consulta). Sem nota e sem Aprender.

> Pendente: a lista filtra por `lemma` e o detalhe por `lemma_key`. Os dois critérios podem divergir (um kanji aparece na lista e some no detalhe). Sem default de unificação neste PR.

Estados vazios no mesmo padrão das palavras, copy adaptado:

- Lista sem kanji: «Nenhum kanji.» / «Abra uma palavra no Caderno, toque em um kanji e salve-o aqui.»
- Busca sem resultado: «Nenhum resultado.» / «Tente outro kanji, leitura ou significado.»

**Remover do Caderno** no mesmo padrão das palavras: confirmação; apaga a row em `saved_kanji`. Sem card, então sem o ramo de confirmação dupla de card. Nada some sem essa ação.

A lista de **palavras** continua F41–F44: busca por palavra/leitura/nota, filtro por estado, NF11.

Follow-up [#91](https://github.com/murilinhoPs/MangaJP/issues/91): no layout largo a ficha pinna **Salvar kanji**, rola o conteúdo com fade na borda, e abre no navigator raiz para o scrim cobrir Editar / +.

### Ver no Jisho (#152)

> Implementado na [#152](https://github.com/murilinhoPs/MangaJP/issues/152).

Em `/notebook/kanji/:char`, **Ver no Jisho** (`TextButton`, `text2`, à esquerda) fica abaixo dos dados do kanji (ou de «sem dados do dicionário») e antes das palavras do Caderno. Abre `https://jisho.org/search/<literal>%23kanji` (ex.: `先` → `.../search/%E5%85%88%23kanji`). Abertura, falha e privacidade: iguais a [caderno](caderno.md#detalhe-da-palavra-remover-e-jisho-152). A ficha em bottom sheet não ganha o botão nesta entrega.

### Ordem dos traços (#153)

> Implementado na [#153](https://github.com/murilinhoPs/MangaJP/issues/153). Dados, formato e licença: [ADR-0007](../adr/0007-ordem-de-tracos-kanjivg.md); bake em [`tools/build_kanjivg_sqlite`](../../tools/build_kanjivg_sqlite/README.md). Sem `kanjivg.sqlite` no build, o play não aparece (mesmo caso de «caractere sem dados»).

- Botão **play** ao lado do kanji, no detalhe `/notebook/kanji/:char` e na ficha em bottom sheet (rótulo "Ver ordem dos traços", alvo de 44 px ou mais).
- O kanji principal **nunca anima**. Ao tocar no play, abre ao lado dele um **segundo widget**, um quadro quadrado com o kanji desenhado traço a traço, e a animação começa. Antes do toque, esse widget não aparece.
- Sem largura para os dois lado a lado, o segundo widget desce para a linha de baixo, sem corte.
- No widget: **Reproduzir / Pausar**, **Anterior**, **Próximo**, **Repetir** e contador "3 / 6". Alvos de 44 px ou mais.
- Traço atual em destaque; traços feitos na cor do texto; os que faltam, esmaecidos.
- Velocidade fixa: 0,6 s por traço e 0,2 s de pausa (ponto de partida; ajustar no aparelho se precisar).
- Anterior / Próximo pausam a animação. No fim, fica o kanji completo.
- Trocar de kanji ou sair da tela zera e para.
- Reduzir movimento ligado no sistema: o play abre o mesmo widget ao lado, sem animação, com o kanji completo; Reproduzir some; Anterior / Próximo mostram cada traço pronto.
- Leitor de tela: botões rotulados e "traço 3 de 6".
- Caractere sem dados: o botão play e o widget não aparecem; o resto da ficha fica como hoje.
- Contagem: o contador usa os traços do KanjiVG. O número "Traços" continua vindo do KANJIDIC2; os dois podem divergir em alguns kanji.
- Ficha em bottom sheet: o widget entra na área que rola; "Salvar kanji" continua fixo.

Fora desta entrega: desenhar com o dedo, correção de traços, cards de kanji (F38), controle de velocidade, números nos traços, variantes.

Verificação: teste do conversor com amostra; widget dos controles, reduzir movimento e falta de dados; um aparelho ou simulador para ver a animação; prints 390×844 e 1280×800; medir o tamanho do app antes e depois.

> **Adicionar** na aba Kanji (#139) busca um kanji digitado e abre a ficha; salvar grava `origin_page_id = null` — [caderno](caderno.md#adicionar-sem-print-139).

### Fora de escopo

- Flashcards de kanji e SRS de kanji nesta entrega (F45 «fora do SRS»). F38 sai do Won't: [M2b](../roadmap.md#m2b--kanji-no-srs).
- Nota no kanji salvo (F45).
- Edição de texto no detalhe.
- Filtros na aba Kanji (esta entrega).
- Export do Caderno (F46 Could).
- Tokenização (F34 Could) e polish extra de UI do KANJIDIC2 (M3 no recorte antigo da PRD).

## Critérios de aceite

- **AC-kanjidic:** tocar um kanji na ficha da palavra abre a ficha do kanji com on/kun, significados e traços a partir da tabela `kanji` do `jmdict.sqlite` (F24).
- **AC-kanji-miss:** sem linha na tabela `kanji`, a ficha abre, os campos do KANJIDIC2 ficam omitidos e **Salvar kanji** continua disponível. Na aba Kanji e em `/notebook/kanji/:char` aparece «sem dados do dicionário».
- **AC-kanji-save:** **Salvar kanji** na ficha grava `saved_kanji` (`literal` normalizado, `saved_at`, `origin_page_id` nullable) e não cria card, não mexe em `word_states` / `words`. Salvar o mesmo `literal` (já sem IVS/VS) de novo é no-op.
- **AC-kanji-tab:** o Caderno tem a aba **Kanji**; lista mais recentes primeiro, busca por kanji/leitura/significado, sem filtros; detalhe `/notebook/kanji/:char` mostra kanji grande, on, kun, significados, traços e as palavras do Caderno que usam aquele literal; somente leitura, sem nota e sem Aprender.
- **AC-kanji-empty:** lista vazia e busca sem resultado usam o copy acima, no mesmo padrão das palavras.
- **AC-kanji-remove:** **Remover do Caderno** apaga a row em `saved_kanji` após confirmação.
- **AC-kanji-no-srs:** kanji salvo não entra na fila de revisão e não cria `kind = kanji`.
- **AC-kanjidic-attr:** a seção Sobre / Fontes **dentro de `/settings`** (sem rota nova) mostra «KANJIDIC2 © EDRDG, CC BY-SA 4.0» com link para https://www.edrdg.org/wiki/index.php/KANJIDIC_Project.
- **AC-jisho-kanji** (#152): no detalhe de `先`, **Ver no Jisho** abre a página do kanji, também sem linha na tabela `kanji`.
- **AC-strokes-play** (#153): antes do toque só há o kanji e o play; ao tocar, o segundo widget abre ao lado e anima; o kanji principal não muda.
- **AC-strokes-order** (#153): em `先`, 6 traços na ordem do KanjiVG; contador 1/6 a 6/6.
- **AC-strokes-controls** (#153): reproduzir, pausar, anterior, próximo e repetir funcionam.
- **AC-strokes-where** (#153): aparece no detalhe e na ficha em bottom sheet; "Salvar kanji" segue alcançável.
- **AC-strokes-motion** (#153): com reduzir movimento, não há animação e o passo a passo funciona.
- **AC-strokes-miss** (#153): sem dados, sem erro e sem espaço vazio.
- **AC-strokes-offline** (#153): nenhuma chamada de rede no app.
- **AC-strokes-attr** (#153): Sobre / Fontes mostra «KanjiVG © Ulrich Apel, CC BY-SA 3.0», link do projeto (https://kanjivg.tagaini.net), link da licença (https://creativecommons.org/licenses/by-sa/3.0/) e o aviso «Dados convertidos de SVG para SQLite.»

## Como verificar

- Teste de domínio / Drift: migração cria `saved_kanji`; insert; segundo save do mesmo `literal` (com e sem IVS/VS) não duplica; nenhum row em `cards` / `card_srs` / `word_states`; strip bate com `stripVariationSelectors`.
- Teste de widget **phone (390×844) e wide (≥900)**: aba Kanji, detalhe `/notebook/kanji/:char`, ficha com **Salvar kanji**, estados vazios, Remover. Lookup com dados da tabela `kanji` (fixture do `tools/build_jmdict_sqlite/testdata`) e o caso sem linhas de kanji. Com a ficha aberta: significados alcançáveis (sem overlap com o botão fixo); toque em Editar / + não dispara a barra da página.
- Prints conforme [`print-rules.md`](../qa/print-rules.md): **390×844** (emulador ou janela Linux, pasta `android/`) e Linux **1280×800** só a área do app, no `pr-assets`, `print_sizes.txt` no head final. Widget/golden sozinho não conta. macOS / iOS: ou print, ou `n/a: Mac offline (#54)`. Seção Sobre / Fontes em `/settings` (sem rota nova): print com a atribuição KANJIDIC2 (AC-kanjidic-attr).
- `integration_test`: saída real no head final, ou `n/a` com motivo.
- F24 e F45 saíram juntos no [#88](https://github.com/murilinhoPs/MangaJP/pull/88) (fecha [#58](https://github.com/murilinhoPs/MangaJP/issues/58)). Follow-up [#91](https://github.com/murilinhoPs/MangaJP/issues/91): ficha no wide com rolagem, fade e scrim sobre a barra.
