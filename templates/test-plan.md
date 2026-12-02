# План тест-кейсов (Spec-First TDD) — `<feature-slug>`

> **Инвариант Pragmata:** эти тест-кейсы утверждаются человеком в `03-spec-design` ДО написания кода. Dev-агентам в `04-dev` запрещено молча ослаблять или удалять утверждённые `TC-*`.

## Реестр тест-кейсов

| TC ID | Категория (`happy` / `negative` / `edge` / `security` / `ui`) | Уровень (`unit` / `integration` / `contract` / `e2e`) | Workspace | Требование / Scenario | Задача (`tasks.md`) | Given / When / Then |
| --- | --- | --- | --- | --- | --- | --- |
| `TC-01` | `happy` | `integration` | `backend` | `<Scenario из specs/>` | `T-01` | **Given** ... **When** ... **Then** ... |
| `TC-02` | `negative` | `integration` | `backend` | `<Валидация / ошибка>` | `T-01` | **Given** ... **When** ... **Then** ... |
| `TC-03` | `security` | `integration` | `backend` | `<IDOR / права доступа>` | `T-02` | **Given** ... **When** ... **Then** ... |
| `TC-04` | `ui` | `integration` | `frontend` | `<Loading / Error / Empty>` | `T-03` | **Given** ... **When** ... **Then** ... |
