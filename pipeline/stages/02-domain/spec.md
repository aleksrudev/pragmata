---
id: "02-domain"
name: "Стратегический DDD и Нарезка на фичи"
order: 2
contour: "project"
profiles: ["full"]
roles:
  - "ddd-event-stormer"
  - "ddd-terminologist"
  - "ddd-architect"
  - "product-slicer"
reviewer:
  enabled: true
  role: "ddd-reviewer"
  block_on: "blocker"
openspec:
  enabled: true
  operations: ["init-baseline-specs"] # Закладка базовых capability-спек в openspec/specs/
inputs:
  required:
    - "pragmata.yaml"
    - "docs/project/discovery.md"
    - "docs/project/as-is-to-be.md"
    - "docs/project/business-processes.md"
  optional: []
outputs:
  artifacts:
    - path: "docs/project/event-storming.md"
      template: "templates/event-storming.md"
      mode: "create"
    - path: "docs/project/glossary.md"
      template: "templates/glossary.md"
      mode: "create"
    - path: "docs/project/context-map.md"
      template: "templates/context-map.md"
      mode: "create"
    - path: "docs/project/roadmap.yaml"
      template: "templates/roadmap.yaml"
      mode: "create"
    - path: "openspec/specs/"
      template: "adapters/openspec.md"
      mode: "create"
hard_gates:
  on_fail: "block"
  automated:
    - id: "G-02-A1"
      description: "event-storming.md, glossary.md, context-map.md, roadmap.yaml существуют, не пустые, без TBD/TODO; roadmap.yaml валиден как YAML"
      check: "artifacts_exist_and_complete"
    - id: "G-02-A2"
      description: "Базовые capability-спеки в openspec/specs/ созданы и проходят валидацию OpenSpec CLI"
      check: "openspec_validate"
  semantic:
    - id: "G-02-S1"
      description: "Независимый ddd-reviewer в чистом контексте: blockers == 0 (нет неразрешённых омонимов, границы Bounded Contexts консистентны, фичи в roadmap.yaml вертикальны и независимы)"
  human:
    required: true
    approval_focus:
      - "Единый язык (glossary.md) — согласие с терминами и разрешением омонимов/синонимов"
      - "Классификация поддоменов (Core / Supporting / Generic) и границы Bounded Contexts"
      - "Карта интеграций между контекстами (context-map.md)"
      - "Нарезка продукта на вертикальные фичи (roadmap.yaml) и порядок их запуска в worktree"
transitions:
  next: "03-spec-design"              # Переход в фичевый контур для выбранных фич из roadmap.yaml
  feedback_to: ["01-discovery"]
---

# Фаза 02: Стратегический DDD и Нарезка на фичи (`02-domain`)

## 1. Цель и границы

- **Цель:** построить доменную архитектуру продукта (Единый язык, поддомены, *Bounded Contexts*, *Context Map*), заложить базовые capability-спеки в `openspec/specs/` и разрезать крупный продукт на вертикальные фичи (`roadmap.yaml`), пригодные для параллельной разработки в отдельных `git worktree`.
- **Входит в scope:**
  - *Event Storming* (Domain Events, Commands, Actors, Hot Spots);
  - *Ubiquitous Language* (`glossary.md`) с явным разбором синонимов и омонимов;
  - классификация поддоменов (*Core / Supporting / Generic*), выделение *Bounded Contexts* и *Context Map* (Mermaid);
  - базовая структура `openspec/specs/<capability>/spec.md` (по границам контекстов);
  - продуктовая нарезка на вертикальные фичи (`roadmap.yaml`) с приоритетами, зависимостями и `affected_workspaces`.
- **Вне scope (ограничения):**
  - детальные OpenAPI-схемы, таблицы БД, агрегаты и классы (это `03-spec-design`);
  - написание продуктового кода.

---

## 2. Роли и изоляция контекста

- **Под-конвейер ролей (последовательно, в чистых сессиях):**
  1. `roles/ddd-event-stormer.md` — по `business-processes.md` и `as-is-to-be.md` формирует `event-storming.md` (хронология событий, команд, акторов и Hot Spots).
  2. `roles/ddd-terminologist.md` — по `event-storming.md` и `business-processes.md` собирает `glossary.md` (выявляя синонимы и омонимы).
  3. `roles/ddd-architect.md` — по `discovery.md`, `event-storming.md` и `glossary.md` формирует `context-map.md` (поддомены, Bounded Contexts, паттерны интеграции: ACL, Customer-Supplier, Events) и базовый каркас `openspec/specs/`.
  4. `roles/product-slicer.md` — по `discovery.md`, `context-map.md` и `pragmata.yaml` нарезает продукт на вертикальные фичи в `roadmap.yaml` с графом зависимостей и затронутыми воркспейсами.
- **Независимый Reviewer:** `roles/ddd-reviewer.md` — запускается в чистом контексте, проверяет консистентность всех 4 артефактов и `openspec/specs/`.

---

## 3. Процедура выполнения

1. Оркестратор проверяет, что `01-discovery` имеет статус `completed` и `approved`.
2. Последовательно запускает 4 роли под-конвейера (каждая получает только свой минимальный whitelist файлов).
3. Если при *Event Storming* или разборе терминов обнаруживаются критические противоречия в бизнес-процессах, фиксируется откат в `01-discovery` (`feedback_to`).
4. Через `adapters/openspec.md` валидируется базовая структура `openspec/specs/` (`G-02-A2`).
5. Запускается независимый `ddd-reviewer` (`G-02-S1`).
6. При `PASS` всех гейтов Оркестратор выносит резюме и **Gate Report** на **Human Gate 2**.

---

## 4. Артефакты и интеграция с OpenSpec

| Артефакт | Путь | Шаблон | Назначение |
| --- | --- | --- | --- |
| Event Storming | `docs/project/event-storming.md` | `templates/event-storming.md` | Доменные события, команды, акторы, Hot Spots |
| Единый язык | `docs/project/glossary.md` | `templates/glossary.md` | Словарь терминов, синонимы, омонимы по контекстам |
| Карта контекстов | `docs/project/context-map.md` | `templates/context-map.md` | Поддомены, Bounded Contexts, Mermaid-диаграмма связей |
| Дорожная карта фич | `docs/project/roadmap.yaml` | `templates/roadmap.yaml` | Вертикальные фичи (`F-001`..), зависимости, приоритеты, `affected_workspaces` |
| Базовые спеки OpenSpec | `openspec/specs/` | `adapters/openspec.md` | Исходный Source of Truth по capabilities / Bounded Contexts |

- **Взаимодействие с OpenSpec:** через `adapters/openspec.md` инициализируется структура `openspec/specs/` и запускается валидация.

---

## 5. Чек-лист готовности (Definition of Done)

- [ ] Каждый омоним в `glossary.md` разведён по разным *Bounded Contexts*.
- [ ] Каждый *Bounded Context* классифицирован (`Core` / `Supporting` / `Generic`), связи между ними имеют явный паттерн интеграции.
- [ ] Фичи в `roadmap.yaml` — вертикальные инкременты (дают ценность), имеют `slug`, `depends_on`, `affected_workspaces` и могут стартовать параллельно, где нет зависимостей.
- [ ] Базовые `openspec/specs/` проходят валидацию OpenSpec CLI.

---

## 6. Жёсткие гейты (Hard Gates) и Human-in-the-Loop

> **Правило *Fail-Closed*:** переход к фичевому контуру (`03-spec-design`) **запрещён**, пока все гейты ниже не получат `PASS`.

| Gate ID | Тип | Блокирующее условие | Способ проверки / доказательство |
| --- | --- | --- | --- |
| `G-02-A1` | `automated` | `event-storming.md`, `glossary.md`, `context-map.md`, `roadmap.yaml` существуют, без `TBD`/`TODO`, YAML валиден | Проверка файлов / `scripts/check-gates` |
| `G-02-A2` | `automated` | Базовые `openspec/specs/` проходят валидацию OpenSpec CLI | `openspec validate` (exit 0) |
| `G-02-S1` | `semantic` | `ddd-reviewer` в чистом контексте: `blockers == 0`, `open_blockers` пуст | Вердикт Reviewer-агента |
| `G-02-H1` | `human` | Человек явно утвердил Единый язык, границы контекстов и нарезку фич (`state.yaml`: `approved`) | Явное подтверждение пользователя |

---

## 7. Переходы и обратная связь

- **Успешный переход:** Проектный контур (`docs/project/state.yaml`) переходит в `completed`. Для выбранных фич из `roadmap.yaml` создаются ветки `feature/<slug>` + `git worktree` и запускается фичевый контур с фазы `03-spec-design`.
- **Возврат / эскалация:** при неустранимом противоречии в бизнес-логике или scope MVP — откат в `01-discovery`.
