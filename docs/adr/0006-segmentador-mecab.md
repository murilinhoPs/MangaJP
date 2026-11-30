# ADR-0006 — Segmentador = MeCab + IPADIC (`mecab_for_dart`)

- Status: Aceita
- Data: 2026-11-30
- Questão: [#142](https://github.com/murilinhoPs/MangaJP/issues/142)

## Contexto

A F34 (tokenização) foi promovida de Could para Should: o longest match atual gera `きってい` em `ことゆきっていいます` e escolhe homógrafo sem olhar a frase. A #142 pede segmentação com classe gramatical e custo de transição, offline, em Android, iOS, macOS e Linux, com licença compatível com o [ADR-0002](0002-licenca-gpl-yomitan.md) (GPL-3.0).

Candidatos medidos no Mac (macOS 26, ARM; números do spike, não de celular):

| Candidato | Plataformas | Offline | Licença | Medição | Veredito |
| --- | --- | --- | --- | --- | --- |
| `kuromoji` 1.0.5 (Dart puro, IPADIC embutido, 23 MB) | todas | sim, dados embutidos | MIT + IPADIC (NAIST) | init 287 ms AOT; 9–57 µs/frase; RSS 260 MB AOT | **Rejeitado**: `Out of Memory` reproduzível em `よね。`, `そうですね。`, `出かけたくなりますよね。` |
| `mecab_for_dart` 2.0.5 + IPADIC | Android, iOS, macOS, Linux (+web) | sim, dicionário local | MeCab BSD/LGPL/GPL + IPADIC (NAIST) | init 467 ms (JIT); 50–157 µs/frase; RSS 202 MB (JIT) | **Escolhido** |
| `sudachi_dart` 0.0.7 | só macOS e Windows | — | Apache-2.0 | não medido | Rejeitado: sem iOS/Android/Linux |
| `japanese_word_tokenizer` (wakachigaki) | todas | sim | MIT | não medido | Rejeitado: sem POS e sem dicionário |

O `kuromoji` acertou a segmentação (`こと|ゆき|って|いい|ます`), mas o bug de memória em final de frase comum inviabiliza o uso sem fork próprio. O `mecab_for_dart` é bind de MeCab em C++ via native assets, com o mesmo resultado de segmentação e sem o crash.

## Decisão

Segmentação = **MeCab com IPADIC**, pelo pacote `mecab_for_dart`. O dicionário IPADIC vai como asset local (51 MB descompactado, 12,9 MB compactado) e é copiado para o diretório de suporte no primeiro uso, com marcador SHA-256 — mesmo padrão da [#144](https://github.com/murilinhoPs/MangaJP/issues/144). O tokenizer roda num isolate próprio, inicializado uma vez, fora da UI thread; se a inicialização falhar ou passar de 1 s, o lookup cai no longest match atual, sem crash.

## Consequências

- Dependência nova `mecab_for_dart` (hooks/native assets). O build precisa passar em Android, iOS, macOS e Linux no CI; se alguma plataforma quebrar, um ADR novo escolhe outro segmentador — não se remenda o build com script local.
- Atribuição nova em Ajustes → Sobre / Fontes: «MeCab (BSD) e IPADIC (NAIST)» ([settings](../specs/settings.md), NF8). O IPADIC não é domínio público; a nota é obrigatória na distribuição.
- O dicionário não entra no git. Um `tools/fetch_ipadic.sh` (criado na Etapa 1) baixa o `ipadic.zip` do release do pacote para `assets/dict/ipadic/` (gitignored); o CI cacheia o download e os testes de segmentação pulam quando o dicionário não existe.
- A F34 passa a Should e vira duas etapas na [#142](https://github.com/murilinhoPs/MangaJP/issues/142): Etapa 1 segmentação + chips + contrações; Etapa 2 ranking por contexto. Comportamento em [dicionario](../specs/dicionario.md).
- O `Deinflector` Yomitan (ADR-0002) continua para token desconhecido; não é removido nem substituído.
