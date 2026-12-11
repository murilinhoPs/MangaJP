---
updated: 2026-12-10
fase: pronto
---

# Preparo do projeto

Registro **retroativo**. O MangaJP nasceu antes do `/preparar`: o PRD (v1.3), as specs, os ADRs e as
regras de print já existiam quando o processo do template entrou ([`processo-bots.md`](processo-bots.md)).
Este arquivo só declara o estado, para o `/planejar` e os bots não refazerem a entrevista. O material
original (PRD completo v1.3 e o recorte antigo da §18) mora **fora do repo**, no Notion de vitrine e nos
arquivos do Murilo; vale o que está em `docs/`.

`fase`: `inventario` · `entrevista` · `pronto`

Status: `tem` · `parcial` · `falta` · `n/a`
Nível: **trava** (sem isso o /planejar não roda) · **ajuda** (pode ficar para depois)

| # | Item | Nível | Status | Evidência (arquivo §seção) | Destino | Em aberto |
|---|------|-------|--------|----------------------------|---------|-----------|
| 1 | Visão, problema e público | trava | tem | `prd.md` §Visão, §Público | prd.md | |
| 2 | Features com IDs e MoSCoW | trava | tem | `prd.md` §Escopo MoSCoW (F1…F46) | prd.md (Features) | |
| 3 | Decisões técnicas: stack, plataformas, hospedagem, banco | trava | tem | `prd.md`, `README.md`, `adr/0001`–`0007` | prd.md + ADRs | |
| 4 | Fluxos de usuário com erros e estados vazios | trava | parcial | `specs/*.md` (14 specs) | specs/ | `> Pendente:` nas specs |
| 5 | Modelo de dados e glossário | trava | parcial | `README.md`, `lib/core/database/`, `drift_schemas/` | specs | sem glossário próprio |
| 6 | Integrações externas (APIs, auth, limites) | trava | tem | `specs/cloud-vision.md`, ADR-0001 | specs + ADRs | Q-N3 (orçamento Cloud Vision) aberta |
| 7 | Design system e tokens | trava | tem | `lib/core/theme/tokens.json`, ADR-0004 | tokens.json | |
| 8 | Telas ou mockups das features Must | trava | parcial | `qa/telas.md` (gerado dos prints da `pr-assets`) | qa/telas.md | sem mockups no repo |
| 9 | Requisitos não funcionais | ajuda | parcial | `prd.md`, ADR-0003, ADR-0005 | prd.md + specs | |
| 10 | Textos da interface (microcopy, erros) | ajuda | parcial | nas specs de cada tela (UI em pt-BR) | specs | |
| 11 | Logo, ícones, fontes | ajuda | tem | `assets/`, `lib/core/theme/` | tokens.json | |
| 12 | Dispositivos e tamanhos de tela | ajuda | tem | `qa/print-rules.md` (390×844, 1280×800, iPhone 17) | qa/print-rules.md | |
| 13 | Métricas de sucesso do MVP | ajuda | n/a | projeto pessoal, uso do próprio dono | | sem métrica formal |
| 14 | Referências e moodboard | ajuda | n/a | Notion de vitrine | | fora do repo |
| 15 | Dados de exemplo para testes | ajuda | tem | `test/fixtures/manga_test_page.png`, fixtures de dicionário e KanjiVG | issue de setup | |

- `fase: pronto`: os itens `trava` estão `tem` ou `parcial` só por `> Pendente:`, e o dono do projeto
  já trabalha em cima deles (M0, M1 e M2 entregues ou em curso).
- Não há `_import/`: nada a importar. O `/preparar` só roda de novo se um material novo entrar.
- Para o `/planejar`: milestones já existentes e seus nomes (`M2.1`, `M2b`, `D`) ficam como estão no
  [`roadmap.md`](roadmap.md); as issues vivas entram na tabela "Issues por milestone".
