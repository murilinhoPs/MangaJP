# Dicionário

Lookup no [leitor](leitor.md) (`/pages/:id`) e na sheet. Deinflexão: [ADR-0002](../adr/0002-licenca-gpl-yomitan.md). Persistência da ação: [caderno](caderno.md).

## Objetivo

Do tap na forma da página até lemma + gloss, offline, com deinflexão e homógrafos.

## Comportamento

- Dict local `jmdict.sqlite` (read-only): `entries`, `forms`, `sense_pos`, `kanji`. Download once (NF4).
- **F6:** tap no texto + longest-prefix em `forms.text` (a Etapa 1 da F34 troca isto por token quando entrar).
- **F7:** se não houver match exato: deinflect (transforms Yomitan) filtrado por `sense_pos`. Se o filtro zerar tudo: mostra sem filtro + badge «sem filtro POS».
- **F8 / AC-homógrafo:** se `entries.length > 1`, lista. Sem MeCab (Etapa 1 / fallback) o default é a maior `priority` JMdict (ichi1/news1). Na Etapa 2 o ranking por contexto ordena POS → vizinho → `priority` → `uk` → forma exata → leitura: `priority` vem **antes** de `uk` e da leitura ([Segmentação](#segmentação-f34-should-142)). Sem escolha explícita → índice 0 da lista já ordenada. `word_id` do card = entrada confirmada (`jm:<seq>`). Se OCR/heurística tiver kana, preferir match de reading.
- **F9:** sem entrada → «Criar entrada custom» → `custom:<uuid>`, `dict_form = surface`, gloss vazio. `user_note` **obrigatório** para criar card.
- Gloss: **EN** (JMdict) + `user_note` PT manual. Sem LLM (Q-N2).
- **F24 Should:** KANJIDIC2 no lookup (on/kun, significados, traços). Sem flashcard kanji. Tocar um kanji na ficha da palavra abre a ficha do kanji, com **Salvar kanji** (F45 / M2) — [kanji](kanji.md). F24 e F45 entram no mesmo PR da [#58](https://github.com/murilinhoPs/MangaJP/issues/58).
- NF3 / AC-lookup: p95 < 100 ms com dict em disco.
- **Busca digitada (#139):** termo em japonês, forma exata ou deinflexão (F7), sem segmentação de frase — [caderno](caderno.md#adicionar-sem-print-139).
- Sheet de ação: **Salvar / Aprendendo / Conhecido / Ignorar** — [caderno](caderno.md).
- **Onde o lookup aparece** (F22 / [leitor](leitor.md)): desktop (≥ 900) = drawer 400 px. Mobile com imagem + overlay ligado = sheet **inline** (não modal) acima do TaskDock. Mobile sem imagem (páginas antigas / path órfão) = sheet **modal**. Trocar de termo com o sheet aberto: a seleção do homógrafo volta para a primeira entrada.

## Segmentação (F34 Should, [#142](https://github.com/murilinhoPs/MangaJP/issues/142))

Estado: Etapa 1 na `main` (#158). Etapa 2 (ranking) na `main` (#160). Toque em pontuação na `main` (#161). Sem MeCab, o fallback continua na prioridade do JMdict. Segmentador: [ADR-0006](../adr/0006-segmentador-mecab.md) (MeCab + IPADIC via `mecab_for_dart`), offline.

- **Tokens:** cada frase do balão vira tokens brutos com superfície, offsets no texto original, POS (com subcategoria), `基本形` e leitura, num isolate próprio. Os offsets são calculados casando cada superfície em ordem no texto (o MeCab não os devolve).
- **Estado do segmentador:** inicializa uma vez, fora da UI thread, e está `pending`, `ready` ou `failed`. Toque com `pending` espera no máximo 1 s; se não ficar `ready`, usa o longest match atual naquele toque. Enquanto `pending`, toques e chips usam o fallback. Sucesso → `ready`, e os chips são recalculados. Erro → `failed`: longest match até o app reiniciar. Sem crash.
- **Termos:** chips e toque usam **termos**, não tokens brutos. Um termo tem superfície, offsets `[start, end)`, lema e POS do token principal. Ordem de montagem: (1) mesclar nomes; (2) compor predicados; (3) filtrar o que vira chip.
- **Composição de predicados (Etapa 1):** a partir de um 動詞 ou 形容詞 `自立`, o termo absorve os tokens contíguos seguintes que sejam 助動詞, 動詞 `非自立` ou `接尾`, 形容詞 `非自立` ou `接尾`, ou 助詞 `接続助詞` `て`/`で`/`ば`/`ちゃ`/`じゃ`. Para no primeiro token fora dessa lista. Superfície = trecho inteiro (`食べてる`, `いいます`); lema = `基本形` do token principal (`食べる`, `いう`).
- **Substantivo + する (Etapa 1):** 名詞 `サ変接続` seguido de token com `基本形` = `する` (comparar o `基本形`, não a superfície) absorve esse token e as terminações dele, conforme a regra de composição acima, em um termo só (`勉強している`, `勉強した`, `お願いします`). Lema e POS do termo vêm do substantivo.
- **Chips:** só termo de conteúdo, pelo token principal — 名詞, 動詞, 形容詞, 形容動詞, 副詞, 接続詞, 連体詞, 感動詞. Fora: 助詞, 助動詞, 記号, 接尾, 非自立 que não tenham sido absorvidos nem mesclados. O chip mostra a superfície do termo; o lookup usa o lema (`基本形`) em verbo e adjetivo, e a superfície em substantivo (em substantivo + する, só a do substantivo). Sem pedaço de palavra: os limites são os dos termos.
- **Nome próprio (Etapa 1):** sequência de ≥ 2 名詞 (sem 接尾; `非自立` conta, como o `こと` de `ことゆき`) seguida de `って`/`っていう` ou de `さん`/`ちゃん`/`くん`/`君`/`様` vira **um** termo com a superfície inteira (`ことゆき`). `と` e `や` não disparam a mescla, porque também ligam substantivos comuns. A mescla acontece antes do filtro de chips. Sem acerto no JMdict → fluxo de entrada custom.
- **Nomes desconhecidos:** a regra de vizinho acima continua definindo os termos; leitura e tipo vêm do [JMnedict](#nomes-próprios-jmnedict-168).
- **Interjeições:** 感動詞 entra nos chips. Expressão que o IPADIC trata como um token só (`そうですね`) aparece inteira, sem divisão.
- **Toque:** qualquer ponto em `[start, end)` abre o termo, inclusive nas terminações (`てる` em `食べてる` abre 食べる) e no nome mesclado. 助詞/助動詞 fora de um termo composto, e o `ん` 名詞 `非自立` que não foi mesclado, andam para o termo de conteúdo à esquerda; sem termo à esquerda, longest match naquele toque. Outro `名詞` `非自立` (`こと` em `行くことがある`) não vira chip: `tapTerms` cria um termo só de toque (sem chip) para essa superfície entrar no ranking. O #137 passa a usar o termo, não o longest-prefix.
- **Toque em pontuação (#161):** se o caractere tocado não é kana nem kanji (。、！？「」… espaço, dois-pontos etc.), o lookup vai para o kana/kanji mais próximo **à direita**; se não houver, **à esquerda**. `ー` e `ｰ` não são pontuação (entram na faixa de kana/kanji): o toque no ー de ラーメン abre 拉麺. Texto só de pontuação mostra «Nenhuma entrada no dicionário.» (SnackBar no phone, erro no drawer), sem crash.
- **Contrações (Etapa 1):** MeCab separa o verbo da terminação e dá o lema; a composição acima junta os dois: `食べてる`→食べる, `行っちゃう`→行く, `しなきゃ`→する. O deinflect Yomitan continua como segunda tentativa para token desconhecido.
- **Ranking (Etapa 2):** define a ordem das entradas e, portanto, o default. Ordem no código: POS do termo × `sense_pos`, pistas do vizinho, `priority` do JMdict, e só então `uk`, forma exata e leitura do MeCab. (1) POS: classe do token principal contra `sense_pos`; `名詞` com subtipo `形容動詞語幹` também casa com `adj-na`, então `大切な日` abre 大切, não 大切り, e o mesmo vale para 静か. (2) Vizinho: 助詞/助動詞 imediatamente depois prefere o que não é `n-pr`; nome mesclado prefere `n-pr`. (3) `priority` JMdict. Desempates, nesta ordem: (4) `uk` só com superfície só kana (`こと` gramatical → **事**, não 琴, os dois com a mesma prioridade); (5) forma exata, comparada com o termo de consulta (`term.lookup` / forma de dicionário, **não** a superfície flexionada) quando essa forma tem kanji; (6) leitura do MeCab só em termo sem flexão (`surface == lookup`; katakana comparado como hiragana); ignorada em nome mesclado, termo composto e termo flexionado. O `こと` gramatical (名詞 `非自立`) entra nesse ranking pelo termo só de toque, sem chip. `uk` e leitura não passam na frente de POS, vizinho nem de uma `priority` maior, então いい, 帰る, 橋, 玉 e 琴 (`こと`) não perdem para 謂, 蛙, 嘴, 偶 e 琴 (`きん`). As outras entradas continuam listadas na sheet.
- **Cache (Etapa 1, cobre a [#141](https://github.com/murilinhoPs/MangaJP/issues/141)):** guarda por texto de crop só a análise e o lookup (tokens, termos, offsets, lema, entradas candidatas); invalida quando o texto muda. O estado do Caderno (salvo, aprendendo, conhecido, ignorado) não entra no cache: é reaplicado ao mostrar os chips. Resultado do fallback não é guardado.
- **Latência:** segmentar balão de 60 caracteres ≤ 5 ms com o segmentador quente. NF3 (p95 < 100 ms) conta o toque inteiro.

## Nomes próprios: JMnedict (#168)

> Aprovado em 2026-12-08; ainda não implementado ([#168](https://github.com/murilinhoPs/MangaJP/issues/168)).

Dá leitura e tipo a nomes próprios, offline, sem passar na frente de palavra comum.

- **Dados:** `assets/dict/jmnedict.sqlite` (read-only, fora do git), gerado pela ferramenta do JMdict e **empacotado junto do app**. O build nativo o gera quando falta e para se a geração falhar, como o JMdict ([#129](https://github.com/murilinhoPs/MangaJP/issues/129)). A cópia para o disco só acontece na primeira consulta de nome, não na abertura do app.
- **Quando consulta:** (a) o JMdict não tem o termo; ou (b) o contexto indica nome (nome mesclado, ou termo seguido de `さん`/`ちゃん`/`くん`/`君`/`様`).
- **Ordem:** com contexto de nome (caso b): JMdict `n-pr`, demais entradas do JMdict, e só então JMnedict. Sem contexto de nome, `n-pr` não sobe e o ranking das palavras comuns não muda. Com `さん`/`ちゃん`/`くん`, nomes de pessoa vêm antes de lugares; no resto, a ordem do arquivo.
- **Ficha:** rótulo «nome próprio», tipo (sobrenome, nome, lugar, estação, pessoa, empresa, outro) e leitura. Várias leituras aparecem em lista; a primeira não é garantia.
- **Primeira consulta de nome:** enquanto o arquivo é copiado e preparado, a ficha mostra «Procurando nomes…», sem travar a tela. Entradas do JMdict, se houver, não esperam essa preparação.
- **Ações no nome:** só **Salvar** ([caderno](caderno.md#nomes-próprios-168)). Sem Aprendendo, Conhecido ou Ignorar, e sem card.
- **Busca digitada:** em **Adicionar**, o JMnedict entra quando o JMdict não tem o termo. A lista mostra também as escritas da entrada no JMnedict (sem repetir a escrita digitada), para distinguir nomes com a mesma leitura e tipo, como `ことゆき`: `琴雪` e `事行` (#180). São informações da entrada, não uma substituição do nome digitado: ao salvar, o texto original e o ID escolhido são preservados.
- **Sem acerto:** entrada custom, como hoje. Ela também continua disponível quando os nomes achados não servem e o JMdict não tem o termo.
- **Arquivo ausente ou com erro:** busca segue só com o JMdict, sem crash.
- **Limite conhecido:** `千鶴屋` não existe no JMnedict (`千鶴` existe). Esta entrega não junta o `屋` nem muda a segmentação.
- **Tamanho:** SQLite de teste com 743.702 entradas, 68 MB (26 MB com gzip), medido em 2026-12-08. O tamanho do app final não foi medido.

Fora: furigana sobre o texto, tradução de nomes, download opcional em Ajustes, seção «Também é nome» para palavra comum fora dos casos (a) e (b).

## Critérios de aceite

- **AC-lookup:** toque em forma flexionada do GT resolve lemma via deinflexão em < 100 ms p95 com dict local.
- **AC-homógrafo:** >1 entrada JMdict → sheet lista; default = maior `priority` (Etapa 1 / sem MeCab) ou a primeira do ranking POS → vizinho → `priority` → `uk` → forma exata → leitura (Etapa 2, AC-rank-uk / AC-rank-leitura); card usa a entrada confirmada.
- **AC-note:** `user_note` de custom aparece no detalhe do Caderno e no verso do card; o Caderno não oferece edição.
- **AC-seg-frase:** `ぼ、ぼくは、ことゆきっていいます！` não gera `きってい`; separa `ことゆき` (nome), `って` e `いいます`.
- **AC-seg-chips:** chips sem partícula, sem pedaço de palavra, na ordem da frase; cada chip abre a entrada da forma de dicionário.
- **AC-seg-contracao:** `食べてる`→食べる, `行っちゃう`→行く, `しなきゃ`→する, cada um em um chip com a superfície inteira; tocar na terminação abre o mesmo termo.
- **AC-seg-nda:** `狐に噛まれたんだ` mostra os chips `狐` e `噛まれた` (→噛む); `ん` e `だ` não viram chip, e tocar neles abre 噛む.
- **AC-seg-composto:** `見てください`→見る e `勉強している`→勉強, um chip cada.
- **AC-seg-pending:** com a inicialização atrasada, o toque responde pelo fallback; quando fica `ready`, os chips passam a usar termos sem reabrir a tela.
- **AC-seg-estado:** depois de Salvar ou Conhecido, o chip mostra o estado novo sem o texto do crop mudar.
- **AC-rank-uk:** `こと` gramatical, tocado no balão com os tokens reais de `行くことがある` (名詞 `非自立`, termo só de toque, sem chip), abre **事** primeiro; `いい`, `かえった` (帰る), `はし` (橋) e `たま` (玉) abrem a entrada comum, não 謂 / 蛙 / 嘴 / 偶.
- **AC-rank-leitura:** a leitura do MeCab só desempata depois de POS, vizinho e `priority`; em `琴を弾く` o 琴 abre 琴 «koto» primeiro mesmo com o MeCab lendo キン. Em termo flexionado, nome mesclado ou termo composto, a leitura não altera a ordem.
- **AC-tap-pontuacao:** toque em pontuação (。、！？「」… espaço, dois-pontos) vai ao kana/kanji mais próximo à direita, senão à esquerda (`：もうすぐ、大切な日なんだから` abre a primeira palavra; `猫、犬` no `、` abre 犬); texto só de pontuação mostra «Nenhuma entrada no dicionário.» sem crash; `ー` e `ｰ` não são pontuação (ー de ラーメン abre 拉麺).
- **AC-seg-fallback:** sem o dicionário do MeCab, o lookup antigo responde e os chips continuam, sem crash.
- **AC-seg-offline:** nenhuma chamada de rede no lookup nem na segmentação.
- **AC-seg-perf:** p95 do toque < 100 ms com dicionário local; primeira inicialização não bloqueia a tela.
- **AC-name-fallback** (#168): em `ことゆきっていいます`, tocar em `ことゆき` mostra entradas de nome com tipo e leitura.
- **AC-name-common** (#168): palavra comum que também é sobrenome, sem contexto de nome, não consulta o JMnedict; com contexto de nome, o JMdict continua primeiro.
- **AC-name-loading** (#168): na primeira consulta de nome, a ficha mostra «Procurando nomes…» até os resultados chegarem, e a tela continua respondendo.
- **AC-name-miss** (#168): `千鶴屋` não quebra; os termos continuam como hoje.
- **AC-name-actions** (#168): ficha de nome oferece só Salvar.
- **AC-name-nodata** (#168): sem o arquivo, o lookup é igual ao atual.
- **AC-name-offline** (#168): nenhuma chamada de rede.
- **AC-name-perf** (#168): p95 do toque < 100 ms, com o arquivo já copiado.

> Pendente: copy e campos da UI «criar custom» além de `user_note` obrigatório.
> Pendente: regra exata da preferência de reading quando há kana no OCR, fora do caso coberto pelo ranking da Etapa 2.
