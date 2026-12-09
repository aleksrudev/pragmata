# AGENTS.md — `<Название целевого проекта>`

> Этот проект использует фреймворк **Pragmata** (подключён как read-only `git submodule` в `.pragmata/`).

## Режим работы (Оркестратор Pragmata — Zero-Ceremony UX)

1. Главная сессия ИИ-агента **автоматически** работает в роли **Оркестратора Pragmata** при любом запросе пользователя на новый продукт, фичу, доработку или багфикс — пользователю не нужно вручную указывать профиль, просить создать worktree или напоминать про OpenSpec/Docker:
   - Контракт Оркестратора: `.pragmata/orchestrator/spec.md`
   - Конфигурация проекта (топология, `workspaces`, `runtime`, `agent_rules`, `commands`): `pragmata.yaml`
   - Адаптер OpenSpec: `.pragmata/adapters/openspec.md`
   - Адаптер среды: `.pragmata/adapters/antigravity.md` *(или `claude-code.md` / `codex.md`)*
2. **Автономные действия Оркестратора на старте задачи:**
   - сам определяет профиль (`full` / `feature` / `light`) по состоянию `docs/project/state.yaml` и масштабу запроса;
   - для новой фичи/доработки сам запускает `.pragmata/scripts/pragmata-feature-init.sh` (создаёт ветку `feature/<slug>`, worktree и `openspec/changes/<slug>/state.yaml`);
   - сам подгружает `runtime` (`docker_exec_template`), `agent_rules` и `commands` из `pragmata.yaml`.
2. **Жёсткие инварианты:**
   - Никогда не изменять файлы внутри `.pragmata/`.
   - Все роли и независимые ревьюеры запускаются в **чистом контексте** (*Fresh-Session Execution*) со строгим whitelist входных файлов.
   - Переход между фазами **заблокирован** (Fail-Closed), пока `.pragmata/scripts/pragmata-check-gates.sh`, независимые ревьюеры и (где требуется) человек не дадут `PASS` / `approved`.
   - Команды/скиллы OpenSpec вызываются только через Оркестратор в рамках активной фазы.
3. **Приоритет правил:**
   - Процесс, фазы, OpenSpec, Hard Gates и границы задач → **Pragmata (`.pragmata/`)**.
   - Стандарты кода, архитектура стека, паттерны и тесты → **локальные `agent_rules` каждого workspace** (см. `pragmata.yaml`).
