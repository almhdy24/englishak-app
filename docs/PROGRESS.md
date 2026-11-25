# ENGLISHAK app — PROGRESS (resume from the first non-done item)

Shell note (Termux): `find`/`grep` are broken shell functions; use `command find` / `command grep`.
Memory: ~700 MB free. Never run flutter build/gradle locally. Pure logic lives in `packages/englishak_core` (tested with `dart test`).

| Phase | Task | Status |
|---|---|---|
| 0 | Read web project, docs/00-plan.md | done |
| 1 | bin/export-app-pack.php (web repo), run, sizes → docs/01-packs.md | todo |
| 2 | Flutter skeleton, tokens generator, fonts | todo |
| 2 | englishak_core: scoring, answers, leitner, review, sessions, week, arabic, games logic + tests | todo |
| 2 | App DB (sqflite) + repositories | todo |
| 2 | Screens: home, lesson runner, review, notebook, challenge, exam, games, journey, tips, recorder, parent summary, settings/about | todo |
| 3 | Licensing (RSA verify, clock guard, AES content), web endpoint + admin action, flavors, play-policy notes | todo |
| 4 | Pack downloads/updates (signed manifest, resumable, atomic), optional sync | todo |
| 5 | A11y/quality pass, privacy.php update | todo |
| 6 | CI workflow, release checklist, icon/splash | todo |

## Decisions
- sqflite (no codegen), Riverpod? → see Phase 2 decision.

## Files touched
- docs/00-plan.md, docs/PROGRESS.md, .gitignore

## Next step
Phase 1: bin/export-app-pack.php in the web repo.
