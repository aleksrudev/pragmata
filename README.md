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

1. **Подключите Pragmata как `git submodule`:**
   ```bash
   git submodule add <url-to-pragmata> .pragmata
   ```
2. **Инициализируйте OpenSpec** в целевом проекте (по документации официального OpenSpec CLI).
3. **Создайте конфиг проекта** `pragmata.yaml` по шаблону [templates/pragmata.yaml](templates/pragmata.yaml) — укажите `topology`, `workspaces` (пути бэка/фронта, их локальные `agent_rules` и команды `lint` / `typecheck` / `test` / `security` / `build`) и добавьте `.worktrees/` в `.gitignore` целевого проекта (чтобы фичевые worktree оставались внутри sandbox агентских IDE/CLI).
4. **Подключите точку входа Оркестратора** в корневом `AGENTS.md` (и/или `CLAUDE.md`) по шаблону [templates/target-AGENTS.md](templates/target-AGENTS.md).
5. **Запустите новую фичу в изолированном `git worktree`:**
   ```bash
   .pragmata/scripts/pragmata-feature-init.sh my-feature \
     --base develop \
     --workspaces backend,frontend
   ```
   *(Для `multi-repo` добавьте `--extra-repo backend:../my-api --extra-repo frontend:../my-web`.)*
6. **Проверка жёстких гейтов** (запускается Оркестратором или вручную):
   ```bash
   .pragmata/scripts/pragmata-check-gates.sh \
     --stage 03-spec-design \
     --slug my-feature \
     --has-frontend \
     --run-openspec
   ```
7. **Уборка после merge PR в `develop`/`master`** (удаляет worktree и слитую ветку, обновляет и коммитит `roadmap.yaml`):
   ```bash
   .pragmata/scripts/pragmata-feature-cleanup.sh my-feature --delete-branch --commit-roadmap
   ```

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
