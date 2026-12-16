# Pragmata

Декларативный фреймворк для агентской веб-разработки (backend / frontend) с фокусом на **удобство разработки (DX)**, строгую изоляцию контекста ролей, **OpenSpec (Spec-Driven Development)**, **Spec-First TDD** и параллельную работу над фичами через **Git Flow + `git worktree`**.

![Pragmata Process](docs/assets/pragmata-process.svg)

---

## Ключевые идеи

- **Подключается как `git submodule` (`.pragmata/`):** ядро фреймворка остаётся read-only и не смешивается с кодом и спецификациями вашего проекта.
- **5 фаз, 2 контура — без усталости от аппрувов:**
  - *Проектный контур (`develop` / `main`, 1 раз на продукт/эпик):* `01-discovery` (AS-IS → TO-BE, БА) → `02-domain` (стратегический DDD + Единый язык + нарезка на вертикальные фичи `roadmap.yaml`).
  - *Фичевый контур (изолированный `feature/<slug>` worktree + OpenSpec):* `03-spec-design` (СА + тактический DDD + условный UI/UX + тест-кейсы `TC-*` + задачи) → `04-dev` (параллельные `backend-dev` / `frontend-dev` + `code-reviewer` & `security-reviewer`) → `05-verify-ship` (QA, Traceability Matrix 100% `TC-*`, `openspec archive`, PR).
  - На обычную фичу — всего **2 остановки с человеком**: до кода (`03-spec-design`) и на приёмке (`05-verify-ship`).
- **Fresh-Session Isolation & независимые ревьюеры:** каждая роль и каждый ревьюер запускаются в чистом контексте со строгим whitelist входных файлов.
- **Жёсткие гейты (*Fail-Closed*):** переход на следующую фазу невозможен без `PASS` по `automated`, `semantic` (`blockers == 0`) и `human` (`approved` в `state.yaml`) проверкам.
- **Любая топология репозиториев:** `single-repo`, `monorepo` или `multi-repo` через единую абстракцию `workspaces` в `pragmata.yaml`. Процесс задаёт Pragmata, **стандарты кода и стека — локальные `agent_rules` вашего бэка и фронта**.
- **Spec-First TDD + 2-слойный Security:** тест-кейсы `TC-*` утверждаются человеком до кода; Dev-агенты работают по `Red → Green → Refactor` без права ослаблять `TC-*`; в `04-dev` прогоняются `commands.security` и независимый `security-reviewer` (OWASP / секреты / IDOR).

---

## Поддерживаемые среды (v0.1)

- **Antigravity** — [adapters/antigravity.md](adapters/antigravity.md)
- **Claude Code** — [adapters/claude-code.md](adapters/claude-code.md)
- **Codex** — [adapters/codex.md](adapters/codex.md)
- **OpenSpec CLI & Skills** — [adapters/openspec.md](adapters/openspec.md)

---

## Быстрый старт в целевом проекте

1. **Подключите Pragmata как `git submodule` и запустите авто-инициализацию:**
   ```bash
   git submodule add https://github.com/aleksrudev/pragmata.git .pragmata
   .pragmata/scripts/pragmata-init.sh
   ```
   Скрипт сам определит топологию (`single-repo` / `monorepo` / `multi-repo`), просканирует воркспейсы (`backend` / `frontend`), найдёт локальные `agent_rules` и команды проверок, сгенерирует `pragmata.yaml` и `AGENTS.md`, обновит `.gitignore` (`.worktrees/` и `separate_repo`), создаст `docs/project/` и запустит `openspec init`.
2. **Проверьте `pragmata.yaml`** (при использовании Docker — сверьте имена образов и сети в `runtime.docker_exec_template`) и закоммитьте базу:
   ```bash
   git add . && git commit -m "chore: bootstrap project with Pragmata"
   ```
3. **Просто опишите продукт или задачу обычным языком** в новой сессии Antigravity / Claude Code / Codex — Оркестратор Pragmata сам определит профиль (`full` / `feature` / `light`), создаст изолированный `git worktree` (через `.pragmata/scripts/pragmata-feature-init.sh`), прогонит роли, ревьюеров, гейты и уберёт за собой после merge (`.pragmata/scripts/pragmata-feature-cleanup.sh <slug> --delete-branch --commit-roadmap`).

---

## Структура репозитория Pragmata

```text
.
├── docs/
│   ├── architecture.md          # Полная архитектура фреймворка
│   └── assets/
│       └── pragmata-process.svg # Векторная схема процесса
├── orchestrator/
│   └── spec.md                  # Контракт Оркестратора (Control Loop, инварианты, Gate Report)
├── pipeline/
│   ├── profiles/                # Профили запуска (full.yaml, feature.yaml, light.yaml)
│   └── stages/                  # Формальные спецификации 5 фаз (01-discovery .. 05-verify-ship)
├── roles/                       # 19 декларативных ролей (исполнители + 5 независимых ревьюеров)
├── templates/                   # Шаблоны pragmata.yaml, state.yaml, target-AGENTS.md и артефактов
├── adapters/                    # Адаптеры OpenSpec, Antigravity, Claude Code, Codex
└── scripts/                     # Портативные bash-утилиты (feature-init, check-gates)
```

---

## Статус

**MVP v0.1** — ядро спецификаций, ролей, шаблонов, адаптеров и DX-скриптов готово к пилотному прогону (*dogfooding*) на тестовых веб-проектах. Подробности архитектуры — в [docs/architecture.md](docs/architecture.md).
