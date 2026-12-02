---
id: "adapter-antigravity"
version: "0.1"
environment: "Antigravity"
subagents: "native"
---

# Адаптер среды: Antigravity (`adapters/antigravity.md`)

## 1. Подключение в целевом проекте
В корне целевого проекта создаётся `AGENTS.md` (по шаблону `.pragmata/templates/target-AGENTS.md`), который назначает главную сессию **Оркестратором Pragmata** со ссылкой на `.pragmata/orchestrator/spec.md`.

## 2. Запуск независимых ролей и ревьюеров (Fresh-Session Execution)
Оркестратор в Antigravity использует встроенный инструмент **`invoke_subagent`** для строго изолированного запуска каждой роли:

- **Роли-исполнители** (`product-discovery`, `business-analyst`, `ddd-*`, `system-analyst`, `tactical-architect`, `ui-ux-designer`, `test-designer`, `tech-decomposer`, `backend-dev`, `frontend-dev`, `qa-verifier`):
  - `TypeName: "self"` (полный набор инструментов для чтения/записи артефактов и запуска команд).
  - `Role`: точное имя роли (например, `"Backend Developer"`, `"DDD Architect"`).
  - `Prompt`: **только** `Minimal Context Bundle` из Фазы 3 `.pragmata/orchestrator/spec.md` (путь к `.pragmata/roles/<role>.md`, точный whitelist входных файлов, целевые `outputs`, `workspace_root`, локальные `agent_rules` workspace).
- **Независимые ревьюеры** (`discovery-ba-reviewer`, `ddd-reviewer`, `spec-arch-reviewer`, `code-reviewer`, `security-reviewer`):
  - `TypeName: "research"` (read-only доступ, гарантированно не правит файлы!) или `"self"` с явным запретом на запись, если нужен запуск read-only `git diff`.
  - В промпт **запрещено** включать историю рассуждений автора — только `inputs`, `outputs` / `git diff`, `glossary.md`, `agent_rules` и чек-лист ревьюера.

## 3. Параллельный запуск в `04-dev`
При наличии в `tasks.md` независимых задач с разведёнными зонами файлов (например, `backend-dev` и `frontend-dev`) Оркестратор вызывает два `invoke_subagent` параллельно в одном ходе, указывая каждому свой `workspace_root` и свои `agent_rules`.

## 4. Запуск скриптов и гейтов
Перед сменой фазы Оркестратор вызывает `.pragmata/scripts/pragmata-check-gates.sh` через `run_command` и включает вывод в **Gate Report**.
