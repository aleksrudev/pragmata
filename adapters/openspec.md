---
id: "openspec-adapter"
version: "0.1"
tool: "OpenSpec CLI & Skills"
role: "Тонкий слой-адаптер между Оркестратором Pragmata и официальным OpenSpec"
---

# Адаптер OpenSpec (`adapters/openspec.md`)

## 1. Принцип интеграции (Единый дирижёр)

- Целевой проект использует **официальный CLI и скиллы OpenSpec**.
- **Единый дирижёр — Оркестратор Pragmata:** команды и скиллы OpenSpec вызываются **только** в рамках разрешённых операций (`openspec.operations`) текущей фазы пайплайна.
- Все конкретные команды OpenSpec CLI и соглашения директорий собраны в этом файле: при обновлении версии OpenSpec правится только `adapters/openspec.md`, а не спецификации фаз.

---

## 2. Маппинг директорий OpenSpec ↔ Pragmata

| Директория OpenSpec | Контур Pragmata | Назначение |
| --- | --- | --- |
| `openspec/specs/<capability>/spec.md` | **Проектный контур** (`develop` / `main`) | **Source of Truth:** живые спецификации текущих возможностей системы, структурированные по *Bounded Contexts* / capabilities. Не правятся вручную во время фичи — обновляются через `archive`. |
| `openspec/changes/<slug>/` | **Фичевый контур** (`feature/<slug>` worktree) | Изолированная папка активной фичи: `proposal.md`, `specs/<capability>/spec.md` (дельты), `design.md`, `ui-spec.md`, `test-plan.md`, `tasks.md`, `verification-report.md`, `state.yaml`. |
| `openspec/changes/archive/YYYY-MM-DD-<slug>/` | **Архив** | Завершённые фичи после `openspec archive`: история решений сохраняется, не засоряя активный контекст агентов. |

---

## 3. Операции по фазам Pragmata

| Операция в `spec.md` | Фаза | Действие через OpenSpec CLI / скиллы |
| --- | --- | --- |
| `init-baseline-specs` | `02-domain` | При первом запуске в проекте — инициализация `openspec/` (`openspec init`, если ещё не выполнен) и создание базовых capability-спек в `openspec/specs/<context>/spec.md`. |
| `propose` | `03-spec-design` | Создание папки `openspec/changes/<slug>/` и `proposal.md` (зачем и что меняется: AS-IS → TO-BE фичи). |
| `spec-delta` | `03-spec-design` | Создание дельта-спек `openspec/changes/<slug>/specs/<capability>/spec.md` с явными секциями `## ADDED Requirements`, `## MODIFIED Requirements`, `## REMOVED Requirements` и сценариями `WHEN / THEN`. |
| `validate` | `02-domain`, `03-spec-design`, `05-verify-ship` | Машинная проверка структуры и формата спеков: `openspec validate <slug> --strict` (или `openspec validate --all` для проектного контура). Любой ненулевой `exit code` = `automated` Hard Gate **FAIL**. |
| `apply` | `04-dev` | Dev-агенты реализуют код строго в границах активного change (`proposal.md`, `specs/`, `design.md`, `ui-spec.md`, `test-plan.md`, `tasks.md`), отмечая выполненные задачи в `tasks.md`. |
| `archive` | `05-verify-ship` | Выполняется **строго после Human Gate 4 и синхронизации ветки со свежим `base_branch`**: `openspec archive <slug> --yes`. Сворачивает дельты в `openspec/specs/` и переносит change в `openspec/changes/archive/YYYY-MM-DD-<slug>/`. |

---

## 4. Формат дельта-спек (памятка для ролей `03-spec-design`)

Внутри `openspec/changes/<slug>/specs/<capability>/spec.md` используются только явные дельты:

```markdown
## ADDED Requirements

### Requirement: <Краткое название требования>
<Понятное описание поведения системы с использованием терминов из glossary.md.>

#### Scenario: <Название сценария (happy path / error / edge)>
- **WHEN** <предусловие и действие пользователя или системы>
- **THEN** <наблюдаемый и проверяемый результат>

## MODIFIED Requirements
...

## REMOVED Requirements
...
```

> Каждый `Scenario` из дельта-спек должен быть отражён в `openspec/changes/<slug>/test-plan.md` под уникальным `TC-*` (Spec-First TDD).
> В `openspec/changes/<slug>/tasks.md` каждая задача обязана оформляться в формате markdown-чекбокса `- [ ] T-01 ...`, иначе `openspec validate --strict` вернёт ошибку.

---

## 5. Правило работы с `archive` в параллельных `git worktree`

Поскольку `openspec archive` модифицирует общие файлы в `openspec/specs/`:
1. **Запрещено** запускать `openspec archive` до прохождения **Human Gate 4** в `05-verify-ship`.
2. **Строго запрещено** подменять `openspec archive` ручным переносом папки (`mv openspec/changes/<slug> openspec/changes/archive/...`): ручной `mv` не сворачивает дельты в `openspec/specs/` и оставляет базовые спецификации устаревшими. Если `openspec archive` вернул ошибку — устранить причину (валидация, формат `tasks.md` или дельт) и повторить команду.
3. Перед `archive` Оркестратор обязательно подтягивает свежий `base_branch` (`develop`/`master`) в фичевую ветку (чтобы получить уже заархивированные дельты других параллельных фич).
4. Если при `archive` возник конфликт в `openspec/specs/`, он решается локально в фичевом worktree до открытия PR, после чего повторно прогоняется `openspec validate`.
