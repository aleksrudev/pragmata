---
id: "adapter-codex"
version: "0.1"
environment: "Codex (CLI / App)"
subagents: "native-or-handoff"
---

# Адаптер среды: Codex (`adapters/codex.md`)

## 1. Подключение в целевом проекте
Codex автоматически читает корневой `AGENTS.md` (и вложенные `AGENTS.md` в директориях воркспейсов).
- Корневой `AGENTS.md` целевого проекта (по шаблону `.pragmata/templates/target-AGENTS.md`) подключает Оркестратор Pragmata (`.pragmata/orchestrator/spec.md`).
- Локальные `backend/AGENTS.md` и `frontend/AGENTS.md` содержат кодовые стандарты соответствующих воркспейсов и имеют приоритет по стандартам кода (`rules_precedence.code_standards: workspace`).

## 2. Запуск независимых ролей и ревьюеров (Fresh-Session Execution)
- **Если в текущей версии Codex доступны субагенты:** Оркестратор делегирует каждую роль и каждого независимого ревьюера в отдельного субагента с `Minimal Context Bundle` (аналогично `adapters/antigravity.md` / `adapters/claude-code.md`).
- **Fallback (Artifact Handoff в чистой сессии):** если субагенты недоступны в конкретном режиме запуска Codex, изоляция контекста обеспечивается через файлы:
  1. Оркестратор фиксирует статус в `state.yaml` и формирует короткую команду/промпт запуска для новой чистой сессии Codex (`codex "..."`), содержащий только путь к `.pragmata/roles/<role>.md`, список файлов из `inputs`, целевые `outputs` и `workspace_root`.
  2. После завершения роли и проверки `.pragmata/scripts/pragmata-check-gates.sh` Оркестратор в главной сессии принимает артефакты и запускает независимого Reviewer в следующей чистой сессии.

## 3. Параллельная работа в `git worktree`
В Codex CLI/App особенно удобно запускать параллельные фичи в отдельных терминалах/сессиях, каждая внутри своего `git worktree`, созданного через `.pragmata/scripts/pragmata-feature-init.sh`.

## 4. Запуск скриптов и гейтов
Перед сменой фазы Оркестратор запускает `.pragmata/scripts/pragmata-check-gates.sh` и прикладывает результат в **Gate Report**.
