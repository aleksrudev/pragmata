---
id: "03-spec-design"
name: "Спецификация, Дизайн, Тест-кейсы и Декомпозиция"
order: 3
contour: "feature"
profiles: ["full", "feature", "light"]
roles:
  - "system-analyst"
  - "tactical-architect"
  - "ui-ux-designer"                  # Условная роль: только если affected_workspaces содержит frontend/fullstack
  - "test-designer"
  - "tech-decomposer"
reviewer:
  enabled: true
  role: "spec-arch-reviewer"
  block_on: "blocker"
openspec:
  enabled: true
  operations: ["propose", "spec-delta", "validate"]
inputs:
  required:
    - "pragmata.yaml"
    - "openspec/changes/<slug>/state.yaml"
    - "openspec/specs/"               # Релевантные capability-спеки (AS-IS)
  optional:
    - "docs/project/glossary.md"
    - "docs/project/context-map.md"
    - "docs/project/roadmap.yaml"
    - "docs/project/business-processes.md"
    - "workspaces.<id>.design_system" # Для ui-ux-designer, если затронут фронт
    - "shared_agent_rules"            # Архитектурные конвенции проекта из pragmata.yaml
outputs:
  artifacts:
    - path: "openspec/changes/<slug>/proposal.md"
      template: "adapters/openspec.md"
      mode: "create"
    - path: "openspec/changes/<slug>/specs/"
      template: "adapters/openspec.md"
      mode: "delta"                   # Дельта-спеки ADDED / MODIFIED / REMOVED
    - path: "openspec/changes/<slug>/design.md"
      template: "adapters/openspec.md"
      mode: "create"                  # Тактический DDD + API-контракты Back↔Front
    - path: "openspec/changes/<slug>/ui-spec.md"
      template: "templates/ui-spec.md"
      mode: "create"                  # Только если затронут frontend/fullstack
      conditional: "has_frontend_workspace"
    - path: "openspec/changes/<slug>/test-plan.md"
      template: "templates/test-plan.md"
      mode: "create"                  # Spec-First TDD: утверждённые TC-01..TC-N до кода
    - path: "openspec/changes/<slug>/tasks.md"
      template: "adapters/openspec.md"
      mode: "create"                  # Атомарные задачи Back/Front с зонами файлов и DAG
hard_gates:
  on_fail: "block"
  automated:
    - id: "G-03-A1"
      description: "Все обязательные артефакты (и ui-spec.md при наличии фронта) существуют, не пустые, без TBD/TODO"
      check: "artifacts_exist_and_complete"
    - id: "G-03-A2"
      description: "Изменение openspec/changes/<slug>/ проходит валидацию OpenSpec CLI"
      check: "openspec_validate"
    - id: "G-03-A3"
      description: "В test-plan.md есть минимум 1 happy-path и 1 негативный/edge-кейс на каждое ключевое требование; каждый TC-* привязан к задаче в tasks.md"
      check: "test_plan_traceability"
  semantic:
    - id: "G-03-S1"
      description: "Независимый spec-arch-reviewer в чистом контексте: blockers == 0 (целостность OpenSpec-дельт, стык API-контрактов Back↔Front, модель auth/прав доступа, реализуемость тактического DDD, полнота UI-состояний и TC-*, атомарность tasks.md)"
  human:
    required: true
    approval_focus:
      - "Дельта-спеки OpenSpec (ADDED / MODIFIED / REMOVED) и API-контракты Back↔Front"
      - "Тактическая модель домена (design.md) и UI-спецификация (ui-spec.md, если есть фронт)"
      - "Реестр тест-кейсов TC-* (test-plan.md) — утверждается ДО написания кода"
      - "План задач и разведение зон файлов (tasks.md)"
transitions:
  next: "04-dev"
  feedback_to: ["02-domain"]
---

# Фаза 03: Спецификация, Дизайн, Тест-кейсы и Декомпозиция (`03-spec-design`)

## 1. Цель и границы

- **Цель:** до написания первой строчки кода полностью зафиксировать поведение фичи в OpenSpec, контракты между бэком и фронтом, тактическую модель DDD, UI-спецификацию (если есть фронт), утверждённые тест-кейсы (**Spec-First TDD**) и атомарный план задач (`tasks.md`).
- **Входит в scope:**
  - `proposal.md` и дельта-спеки OpenSpec (`ADDED` / `MODIFIED` / `REMOVED`);
  - функциональные и нефункциональные требования, модель auth/прав доступа и API-контракты Back↔Front;
  - тактический DDD (агрегаты, сущности, Value Objects, события, репозитории, структура модулей) в `design.md`;
  - **условно для фронта:** `ui-spec.md` (экраны, wireframes/потоки, состояния `default/loading/empty/error/validation`, a11y, опора на `design_system`);
  - **Spec-First TDD:** `test-plan.md` с уникальными `TC-01..TC-N` (happy path, негативные и граничные сценарии, уровень теста `unit|integration|contract|e2e`, целевой workspace);
  - техническая декомпозиция `tasks.md` с графом зависимостей, привязкой к `TC-*` и разведением зон файлов для параллельной работы `backend-dev` и `frontend-dev`.
- **Вне scope (ограничения):**
  - написание продуктового кода и миграций (это `04-dev`);
  - изменение живых `openspec/specs/` напрямую (они обновляются только через `openspec archive` в `05-verify-ship`).

---

## 2. Роли и изоляция контекста

- **Под-конвейер ролей (последовательно, в чистых сессиях):**
  1. `roles/system-analyst.md` — создаёт `proposal.md`, дельта-спеки OpenSpec и API-контракты (с учётом `glossary.md`, `context-map.md`, прав доступа).
  2. `roles/tactical-architect.md` — создаёт `design.md` (тактический DDD с учётом стека воркспейсов из `pragmata.yaml`).
  3. `roles/ui-ux-designer.md` *(условно: только если `affected_workspaces` содержит `frontend` / `fullstack`)* — создаёт `ui-spec.md` на основе дельта-спек, API-контрактов и `design_system`.
  4. `roles/test-designer.md` — формирует `test-plan.md` (`TC-01..TC-N`) по сценариям OpenSpec, контрактам и `ui-spec.md`.
  5. `roles/tech-decomposer.md` — раскладывает `design.md`, `ui-spec.md` и `test-plan.md` на атомарные задачи в `tasks.md` с разведением зон файлов для Back/Front.
- **Профиль `light`:** допускает сокращённый прогон (`system-analyst` + `tech-decomposer` → компактные `proposal.md`, `test-plan.md`, `tasks.md`).
- **Независимый Reviewer:** `roles/spec-arch-reviewer.md` — проверяет все артефакты `openspec/changes/<slug>/` в чистом контексте (включая стык Back↔Front и базовую модель угроз/auth).

---

## 3. Процедура выполнения

1. Оркестратор проверяет предусловия: активна ветка `feature/<slug>` в своём `git worktree`, инициализирован `openspec/changes/<slug>/` (через `adapters/openspec.md`).
2. Прогоняет роли под-конвейера последовательно (пропуская `ui-ux-designer`, если фронт не затронут).
3. Прогоняет `G-03-A1`, `G-03-A2` (`openspec validate`), `G-03-A3`.
4. Запускает независимого `spec-arch-reviewer` (`G-03-S1`).
5. При `PASS` выносит резюме и **Gate Report** на **Human Gate 3** (первая из двух остановок человека на фичу).

> Опционально для особо сложных фич в `state.yaml` можно включить промежуточную паузу после `system-analyst` для раннего согласования API-контрактов.

---

## 4. Артефакты и интеграция с OpenSpec

| Артефакт | Путь | Назначение |
| --- | --- | --- |
| Proposal | `openspec/changes/<slug>/proposal.md` | Зачем и что меняется (AS-IS → TO-BE фичи) |
| Дельта-спеки | `openspec/changes/<slug>/specs/<cap>/spec.md` | Дельты `ADDED` / `MODIFIED` / `REMOVED` со сценариями `WHEN / THEN` |
| Дизайн и контракты | `openspec/changes/<slug>/design.md` | Тактический DDD + API-контракты Back↔Front + auth |
| UI-спецификация | `openspec/changes/<slug>/ui-spec.md` | *(Условно для фронта)* Экраны, состояния, компоненты UI-kit, a11y |
| План тест-кейсов | `openspec/changes/<slug>/test-plan.md` | Реестр `TC-01..TC-N` до кода (Spec-First TDD) |
| Задачи | `openspec/changes/<slug>/tasks.md` | Атомарные задачи Back/Front, DAG зависимостей, зоны файлов, ссылки на `TC-*` |

- **Взаимодействие с OpenSpec:** операции `propose`, создание дельта-спек и `validate` выполняются через `adapters/openspec.md`.

---

## 5. Чек-лист готовности (Definition of Done)

- [ ] Все термины в дельта-спеках и `design.md` соответствуют `docs/project/glossary.md`.
- [ ] Контракты между бэком и фронтом согласованы (DTO, статусы ошибок, авторизация).
- [ ] Для фронта описаны все состояния UI (`default / loading / empty / error / validation`) и базовый a11y.
- [ ] Каждый `TC-*` в `test-plan.md` имеет чёткие предусловия, шаги, ожидаемый результат, уровень теста и привязку к задаче в `tasks.md`.
- [ ] В `tasks.md` явно разделены зоны файлов бэка и фронта для безопасного параллельного запуска в `04-dev`.

---

## 6. Жёсткие гейты (Hard Gates) и Human-in-the-Loop

> **Правило *Fail-Closed*:** переход к `04-dev` **запрещён**, пока все гейты ниже не получат `PASS`.

| Gate ID | Тип | Блокирующее условие | Способ проверки / доказательство |
| --- | --- | --- | --- |
| `G-03-A1` | `automated` | Все обязательные артефакты (+ `ui-spec.md` при фронте) существуют, не пустые, без `TBD`/`TODO` | Проверка файлов / `scripts/check-gates` |
| `G-03-A2` | `automated` | `openspec/changes/<slug>/` проходит валидацию OpenSpec CLI | `openspec validate` (exit 0) |
| `G-03-A3` | `automated` | `test-plan.md` содержит `TC-*` (happy + negative/edge) с привязкой к `tasks.md` | Проверка структуры / скрипт-валидатор |
| `G-03-S1` | `semantic` | `spec-arch-reviewer` в чистом контексте: `blockers == 0`, `open_blockers` пуст | Вердикт Reviewer-агента |
| `G-03-H1` | `human` | Человек явно утвердил спеку, дизайн, `ui-spec.md`, `TC-*` и `tasks.md` (`state.yaml`: `approved`) | Явное подтверждение пользователя |

---

## 7. Переходы и обратная связь

- **Успешный переход:** `04-dev` (Оркестратор обновляет `openspec/changes/<slug>/state.yaml`).
- **Возврат / эскалация:** если в ходе системного анализа обнаружен новый термин-омоним или конфликт границ *Bounded Contexts* — Оркестратор фиксирует `feedback_to: 02-domain` и эскалирует обновление проектного контура человеку.
