# ADR-0007 — Ordem dos traços = KanjiVG em `kanjivg.sqlite`

- Status: Aceita
- Data: 2026-12-04
- Questão: [#153](https://github.com/murilinhoPs/MangaJP/issues/153)

## Contexto

A ficha do kanji mostra só o número de traços. Mostrar a ordem offline exige os caminhos de cada traço. O [KanjiVG](https://kanjivg.tagaini.net/) (© Ulrich Apel, CC BY-SA 3.0) os fornece. Medido na release `r20260714`, zip `main`: 12 650 667 bytes baixados; 6 703 SVGs, 29,0 MB; só os caminhos em texto, 6,4 MB (2,5 MB com gzip). O KANJIDIC2 do app tem 13 108 kanji, então muitos raros ficam sem animação.

## Decisão

- Um passo de build baixa a release fixada e gera `assets/dict/kanjivg.sqlite` (caractere → caminhos em ordem), separado do `jmdict.sqlite`. Só formas padrão, sem números nos traços.
- Os dados são tratados como obra separada: o arquivo convertido continua CC BY-SA 3.0, com aviso e crédito; o código continua GPL-3.0 ([ADR-0002](0002-licenca-gpl-yomitan.md)); nenhum caminho de traço é copiado para dentro do código.

## Consequências

- Sobre / Fontes em `/settings` mostra o crédito do KanjiVG, o link do projeto, o link da [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) e o aviso de que os dados foram convertidos de SVG para SQLite.
- Tamanho medido na implementação (2026-12-08, release `r20260714`): `kanjivg.sqlite` com 6 703 caracteres e 7 831 552 bytes. APK release arm64 de 75 690 878 para 78 424 712 bytes (+2 733 834). Como o `jmdict.sqlite`, o app copia o asset para o disco na primeira abertura da ficha, então o espaço instalado cresce cerca de 7,8 MB a mais.
- Considerar a distribuição conjunta como «mera agregação» é interpretação do projeto, não conferida na GNU, e não é parecer jurídico. Conferir antes de publicar em loja.
- Comportamento em [kanji](../specs/kanji.md#ordem-dos-traços-153).
