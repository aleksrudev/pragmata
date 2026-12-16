---
id: "01-discovery"
name: "Discovery и Бизнес-анализ"
order: 1
contour: "project"
profiles: ["full"]
roles:
  - "product-discovery"
  - "business-analyst"
reviewer:
  enabled: true
  role: "discovery-ba-reviewer"
  block_on: "blocker"
openspec:
  enabled: false
  operations: []
inputs:
  required:
    - "pragmata.yaml"
  optional:
    - "docs/project/idea.md"          # Исходная заметка / бриф пользователя (или ввод в чате)
    - "docs/project/legacy-notes.md"  # Материалы по существующей системе (для brownfield)
outputs:
  artifacts:
    - path: "docs/project/discovery-qa.md"
      mode: "create"                  # Протокол обязательного Discovery-интервью (вопросы, противоречия, ответы человека)
    - path: "docs/project/discovery.md"
      template: "templates/discovery.md"
      mode: "create"
    - path: "docs/project/as-is-to-be.md"
      template: "templates/as-is-to-be.md"
      mode: "create"
    - path: "docs/project/business-processes.md"
      template: "templates/business-processes.md"
      mode: "create"
hard_gates:
  on_fail: "block"
  automated:
    - id: "G-01-A1"
      description: "Все обязательные файлы (discovery-qa.md, discovery.md, as-is-to-be.md, business-processes.md) существуют, не пустые и без TBD/TODO"
      check: "artifacts_exist_and_complete"
  semantic:
    - id: "G-01-S1"
      description: "Независимый discovery-ba-reviewer в чистом контексте не выявил ни одного blocker (ответы из discovery-qa.md учтены, нет скрытых допущений, противоречий в правилах, размытого scope или незакрытых разрывов AS-IS → TO-BE)"
  human:
    required: true
    approval_focus:
      - "Проблема, целевая аудитория и границы MVP (что входит / что вне scope)"
      - "Точность описания текущего состояния (AS-IS), целевого состояния (TO-BE) и gap-анализа"
      - "Ключевые бизнес-процессы, роли/акторы и бизнес-правила"
transitions:
  next: "02-domain"
  feedback_to: []
---

# Фаза 01: Discovery и Бизнес-анализ (`01-discovery`)

## 1. Цель и границы

- **Цель:** превратить сырую идею (или запрос на развитие/переработку существующей системы) в чётко очерченные границы MVP, прозрачную картину **AS-IS → TO-BE** и формализованные бизнес-процессы, пригодные для стратегического DDD.
- **Входит в scope:**
  - формулировка бизнес-проблемы, целевой аудитории, гипотез, метрик успеха и ограничений;
  - фиксация текущего состояния системы/процессов (**AS-IS**), целевого состояния (**TO-BE**) и **gap-анализа**;
  - описание ключевых акторов, бизнес-процессов, бизнес-правил и User Journeys;
  - явный список **Out of Scope** для MVP.
- **Вне scope (ограничения):**
  - выбор конкретных фреймворков/БД, проектирование API, таблиц или микросервисов;
  - нарезка на *Bounded Contexts* и формальный *Event Storming* (это зона фазы `02-domain`).

---

## 2. Роли и изоляция контекста

- **Под-конвейер ролей (последовательно, в чистых сессиях):**
  1. `roles/product-discovery.md` — получает исходный запрос/идею + `pragmata.yaml`, формирует `discovery.md` и черновик `as-is-to-be.md`.
  2. `roles/business-analyst.md` — получает `discovery.md` и `as-is-to-be.md`, уточняет gap-анализ и формирует `business-processes.md` (акторы, процессы, бизнес-правила, User Journeys).
- **Независимый Reviewer:** `roles/discovery-ba-reviewer.md` — запускается в чистом контексте, получает только входы и 3 выходных артефакта, возвращает `blockers` и `suggestions`.
- **Запрещено передавать:** исходный код проекта (кроме явного brownfield-обзора по запросу), детали будущих фич, историю чата других проектов.

---

## 3. Процедура выполнения

1. Оркестратор проверяет наличие исходного брифа/идеи и `pragmata.yaml`.
2. **Обязательный Discovery Interview Gate (`product-discovery`, режим `interview`):**
   - Оркестратор запускает `product-discovery` в режиме `interview` (писать `discovery.md` и `as-is-to-be.md` на этом шаге **запрещено**).
   - Роль разбирает запрос по 6 осям, находит пробелы и противоречия и возвращает 4–7 острых вопросов с вариантами по умолчанию.
   - Оркестратор **останавливается** и проводит с человеком 1–2 коротких раунда интервью, пока не сняты ключевые противоречия. *(Пропускается только если человек явно написал «без вопросов, реши сам» или передал готовый детальный PRD — тогда это фиксируется в `discovery-qa.md`.)*
3. **Синтез (`product-discovery`, режим `synthesize`):** на базе брифа и ответов человека создаёт `discovery-qa.md`, `discovery.md` и `as-is-to-be.md`.
4. **Бизнес-анализ (`business-analyst`):** на базе `discovery-qa.md`, `discovery.md` и `as-is-to-be.md` описывает бизнес-процессы, роли/акторы, бизнес-правила и ключевые User Journeys в `business-processes.md`.
5. Оркестратор прогоняет `G-01-A1` и запускает независимого `discovery-ba-reviewer` (`G-01-S1`).
6. При `PASS` всех автоматических и семантических гейтов Оркестратор выносит резюме и **Gate Report** на **Human Gate 1**.

---

## 4. Артефакты и интеграция с OpenSpec

| Артефакт | Путь | Шаблон | Назначение |
| --- | --- | --- | --- |
| Discovery | `docs/project/discovery.md` | `templates/discovery.md` | Проблема, ЦА, гипотезы, границы MVP, Out of Scope, риски |
| AS-IS / TO-BE | `docs/project/as-is-to-be.md` | `templates/as-is-to-be.md` | Текущее состояние процессов/системы, целевое состояние и gap-анализ |
| Бизнес-процессы | `docs/project/business-processes.md` | `templates/business-processes.md` | Акторы, сквозные процессы, бизнес-правила, User Journeys |

- **Взаимодействие с OpenSpec:** не используется на этой фазе.

---

## 5. Чек-лист готовности (Definition of Done)

- [ ] Чётко разделены `In Scope (MVP)` и `Out of Scope`.
- [ ] Зафиксированы оба состояния — **AS-IS** и **TO-BE** — и явный список разрывов (что меняется / мигрируется).
- [ ] Для каждого ключевого бизнес-процесса указаны акторы, триггер, основной сценарий, исключения и бизнес-правила.
- [ ] Все три файла не содержат `TBD` / `TODO` и пригодны как самодостаточный вход для `02-domain`.

---

## 6. Жёсткие гейты (Hard Gates) и Human-in-the-Loop

> **Правило *Fail-Closed*:** переход к `02-domain` **запрещён**, пока все гейты ниже не получат `PASS`.

| Gate ID | Тип | Блокирующее условие | Способ проверки / доказательство |
| --- | --- | --- | --- |
| `G-01-A1` | `automated` | `discovery.md`, `as-is-to-be.md`, `business-processes.md` существуют, не пустые, без `TBD`/`TODO` | Проверка файлов / `scripts/check-gates` |
| `G-01-S1` | `semantic` | `discovery-ba-reviewer` в чистом контексте: `blockers == 0`, `open_blockers` пуст | Вердикт Reviewer-агента |
| `G-01-H1` | `human` | Человек явно утвердил AS-IS/TO-BE, scope MVP и бизнес-процессы (`state.yaml`: `approved`) | Явное подтверждение пользователя |

---

## 7. Переходы и обратная связь

- **Успешный переход:** `02-domain` (Оркестратор обновляет `docs/project/state.yaml`).
- **Возврат / эскалация:** если `discovery-ba-reviewer` выявил `blockers`, фаза возвращается соответствующей роли (`product-discovery` или `business-analyst`) до исчерпания `max_role_retries`, затем эскалируется человеку.
