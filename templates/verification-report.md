# Отчёт верификации — `<feature-slug>`

## 1. Сводка прогонов
| Workspace | Lint | Typecheck | Unit / Integration / E2E | Security (`commands.security`) | Build |
| --- | --- | --- | --- | --- | --- |
| `backend` | `PASS` | `PASS` | `PASS` | `PASS` / `WARN (pre-existing)` | `PASS` |
| `frontend` | `PASS` | `PASS` | `PASS` | `PASS` / `WARN (pre-existing)` | `PASS` |

## 2. Traceability Matrix (100% покрытие утверждённых `TC-*`)
| TC ID | Уровень | Workspace | Файл / имя теста в коде | Статус (`PASS` / `FAIL`) |
| --- | --- | --- | --- | --- |
| `TC-01` | `integration` | `backend` | `<path/to/test>` | `PASS` |

- **Итого:** `<N>/<N>` утверждённых `TC-*` покрыты и зелёные.

## 3. Проверка UI / a11y и рекомендации
- **UI-состояния (`ui-spec.md`):** `<Проверено / Не применимо>`
- **Рекомендации по обновлению библиотек (`commands.security`):** `<Нет или список: пакет -> текущая/целевая версия -> CVE/причина>`
- **Открытые риски / заметки:** `<Нет или список>`

## 4. Готовая PR-сводка
- **Ветка(и):** `feature/<feature-slug>` → `<base_branch>`
- **Что сделано:** <3–5 буллетов>
- **OpenSpec Archive:** готов к выполнению после Human Gate 4 и синхронизации с `<base_branch>`.
