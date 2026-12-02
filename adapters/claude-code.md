---
id: "adapter-claude-code"
version: "0.1"
environment: "Claude Code"
subagents: "native"
---

# Адаптер среды: Claude Code (`adapters/claude-code.md`)

## 1. Подключение в целевом проекте
В корне целевого проекта создаётся `CLAUDE.md` (или `AGENTS.md` + ссылка из `CLAUDE.md`) по шаблону `.pragmata/templates/target-AGENTS.md`, назначающий главную сессию **Оркестратором Pragmata** со ссылкой на `.pragmata/orchestrator/spec.md`.

## 2. Запуск независимых ролей и ревьюеров (Fresh-Session Execution)
Оркестратор в Claude Code использует встроенный механизм субагентов (**`Agent` / `Task` tool** или проектные `.claude/agents/`):

- **Роли-исполнители:** запускаются как отдельный субагент с чистым контекстом; в prompt передаётся **только** `Minimal Context Bundle` (путь к `.pragmata/roles/<role>.md`, whitelist входных файлов, `outputs`, `workspace_root` и локальные `agent_rules` нужного workspace).
- **Независимые ревьюеры:** запускаются отдельным субагентом (в режиме read-only / с запретом на редактирование файлов) без истории рассуждений автора; возвращают структурированный вердикт `PASS/FAIL`, `blockers`, `suggestions`.

## 3. Параллельный запуск в `04-dev`
Если `tasks.md` разводит зоны файлов бэка и фронта, Оркестратор запускает субагентов `backend-dev` и `frontend-dev` параллельно в одном ответе, передавая каждому только свой `workspace_root` и свои `agent_rules`.

## 4. Интеграция с OpenSpec и скриптами
- Команды OpenSpec вызываются через Bash-инструмент строго по `.pragmata/adapters/openspec.md`.
- Проверка `automated` хард-гейтов выполняется запуском `.pragmata/scripts/pragmata-check-gates.sh` перед выводом **Gate Report**.
