Closes #

**Spec:** docs/specs/... (atualizada? sim / não muda comportamento)
**Head:** <sha de 40 caracteres>
**Tipo:** código / só docs (dispensa prints e QA)

## O que entrou

## Critérios de aceite
- [ ] AC-...

## Testes
<saída real de `flutter analyze && flutter test` + `git rev-parse --short HEAD`; `integration_test` só se a task toca o fluxo coberto (senão `n/a: <motivo>`; suíte só no Mac: `n/a: Mac offline (#54)`)>

## Prints
pr-assets/issue-<N>/<sha7>/ (ou `n/a: <motivo>`)

## Checklist de prints
Mudou design, tela ou tema? Conforme [`docs/qa/print-rules.md`](https://github.com/murilinhoPs/MangaJP/blob/main/docs/qa/print-rules.md). Widget/golden sozinho não conta.

- [ ] **390×844** (emulador ou janela Linux, pasta `android/`), retrato, **sem hover** — obrigatório na nuvem
- [ ] Desktop Linux **1280×800**, **só a área do app** (sem moldura nem title bar; cantos opacos) — obrigatório na nuvem
- [ ] macOS 1x 1280×800 sRGB, sem Display P3 — ou `n/a: Mac offline (#54)`
- [ ] iOS: simulador iPhone 17, qualquer resolução — ou `n/a: Mac offline (#54)`
- [ ] Fluxo de plataforma sem emulador: `n/a: sem emulador (#93)` (e o item comentado na #93)
- [ ] Cores: fundo `#0E0D12` sempre; coral `#FF5C7A` só se a tela tiver elemento coral
- [ ] `print_sizes.txt`: `head:` com o SHA-1 completo (40) + sha256 (64) de cada arquivo final
- [ ] Dado sensível escondido: aviso no PR com o motivo (borrar é o padrão); recorte só com `recorte=<motivo>` na linha do `print_sizes.txt` e declaração aqui
- [ ] Prints no head final (head antigo não vale); janela Linux no lugar de aparelho: `fonte: janela Linux`
- [ ] File picker: pasta neutra `~/MangaJP-QA/` + `test/fixtures/manga_test_page.png` (nunca arquivo pessoal)
- [ ] Layout largo (sidebar, Ctrl+K) só em 1280×800, não no bloco Android

Mac-only com o worker desligado: o item na fila [#54](https://github.com/murilinhoPs/MangaJP/issues/54) tem de existir **antes** do review.

## Registro
- Arquivos alterados:
- Testado por: usuário / usuário + Claude

<!-- Co-authored-by: Nome <email> (se houver coautoria: última linha do corpo, depois de uma linha em branco) -->
