---
id: "04-dev"
name: "Реализация (Backend / Frontend + Security & Code Review)"
order: 4
contour: "feature"
profiles: ["full", "feature", "light"]
roles:
  - "backend-dev"                     # Запускается, если backend/fullstack в affected_workspaces
  - "frontend-dev"                    # Запускается, если frontend/fullstack в affected_workspaces (может параллелиться)
reviewer:
  enabled: true
  roles:                              # Два независимых ревьюера в чистом контексте
    - "code-reviewer"
    - "security-reviewer"
  block_on: "blocker"
openspec:
  enabled: true
  operations: ["apply"]
inputs:
  required:
    - "pragmata.yaml"
    - "openspec/changes/<slug>/state.yaml"
    - "openspec/changes/<slug>/design.md"
    - "openspec/changes/<slug>/test-plan.md"
    - "openspec/changes/<slug>/tasks.md"
    - "openspec/changes/<slug>/specs/"
  optional:
    - "openspec/changes/<slug>/ui-spec.md"       # Передаётся только frontend-dev и его ревьюеру
    - "workspaces.<id>.agent_rules"              # Точечно: backend rules -> backend-dev, frontend rules -> frontend-dev
    - "workspaces.<id>.commands"                 # lint, typecheck, test, security, build
outputs:
  artifacts:
    - path: "<workspace_root>/**"
      mode: "update"                             # Код, миграции и автотесты по TC-* в активном worktree
    - path: "openspec/changes/<slug>/tasks.md"
      mode: "update"                             # Отметки выполнения задач
hard_gates:
  on_fail: "block"
  automated:
    - id: "G-04-A1"
      description: "Все задачи в tasks.md для затронутых воркспейсов выполнены (нет незакрытых обязательных задач)"
      check: "tasks_completed"
    - id: "G-04-A2"
      description: "Проходят команды lint, typecheck, test и build (если заданы) для каждого затронутого workspace"
      check: "workspace_commands_pass"
    - id: "G-04-A3"
      description: "Прогнана команда commands.security (аудит зависимостей / SAST): новые CVE, внесённые фичей, и утечка секретов в коде = жёсткий FAIL; предсуществующие CVE базового стека = WARN (pre-existing) с рекомендацией обновить библиотеки (список пакетов + CVE/причина)"
      check: "workspace_security_audit"
  semantic:
    - id: "G-04-S1"
      description: "Независимый code-reviewer в чистом контексте: blockers == 0 (соответствие design.md, контрактам, локальным agent_rules; утверждённые TC-* не ослаблены и не замоканы фиктивно)"
    - id: "G-04-S2"
      description: "Независимый security-reviewer в чистом контексте: blockers == 0 (нет OWASP-уязвимостей: IDOR/auth, SQLi/XSS/SSRF, утечка секретов/PII)"
  human:
    required: false                              # Человек НЕ дёргается, если все авто-гейты и ревьюеры PASS (только при эскалации)
    approval_focus: []
transitions:
  next: "05-verify-ship"
  feedback_to: ["03-spec-design"]
---

# Фаза 04: Реализация (`04-dev`)

## 1. Цель и границы

- **Цель:** реализовать утверждённые задачи из `tasks.md` по подходу **Spec-First TDD (`Red → Green → Refactor`)**, строго соблюдая локальные `agent_rules` каждого workspace, и довести код до прохождения авто-проверок, `code-reviewer` и `security-reviewer`.
- **Входит в scope:**
  - написание автотестов по утверждённым `TC-*` (**Red**), реализация кода по `design.md` и `ui-spec.md` (**Green**), рефакторинг под `agent_rules` (**Refactor**);
  - миграции БД, обновление API/UI в рамках задач `tasks.md`;
  - исправление всех `blockers` от `code-reviewer` и `security-reviewer`.
- **Вне scope (ограничения):**
  - **запрещено молча менять, ослаблять или удалять утверждённые `TC-*`** из `test-plan.md`;
  - запрещено выходить за пределы `tasks.md` и рефакторить несвязанные модули;
  - запрещено запускать `openspec archive` или мержить ветку (это `05-verify-ship`).

---

## 2. Роли и изоляция контекста

- **Исполнители (Fresh-Session Execution, могут запускаться параллельно по разведённым зонам файлов):**
  - `roles/backend-dev.md` — получает `workspace_root` бэка, **только** `workspaces.backend.agent_rules`, свои задачи из `tasks.md`, `design.md`, `test-plan.md` и релевантные дельта-спеки.
  - `roles/frontend-dev.md` — получает `workspace_root` фронта, **только** `workspaces.frontend.agent_rules`, свои задачи из `tasks.md`, API-контракты, `ui-spec.md`, `test-plan.md`.
- **Приоритет правил:** процесс и границы задач → **Pragmata**; стандарты кода, архитектура стека и стиль тестов → **локальные `agent_rules` целевого workspace**.
- **Независимые ревьюеры (в чистом контексте, без истории Dev-агентов):**
  - `roles/code-reviewer.md` — получает `git diff`, `design.md`, `test-plan.md`, `ui-spec.md` (если фронт) и `agent_rules` затронутых воркспейсов.
  - `roles/security-reviewer.md` — получает `git diff`, API-контракты и `design.md`; проверяет OWASP Top 10, контроль доступа (IDOR), инъекции и утечки секретов/PII.

---

## 3. Процедура выполнения

1. Оркестратор проверяет, что `03-spec-design` имеет `completed` и `human: approved`, а worktree из `feature.worktrees` готовы.
2. Запускает `backend-dev` и/или `frontend-dev` (параллельно, если зависимости в `tasks.md` позволяют; иначе в порядке DAG).
3. Каждый Dev-агент работает строго по циклу **Spec-First TDD**:
   - сначала реализует/подключает тесты для назначенных `TC-*` и убеждается, что они падают (*Red*);
   - пишет реализацию до прохождения тестов (*Green*);
   - приводит код в соответствие с локальными `agent_rules` (*Refactor*).
4. Оркестратор прогоняет `G-04-A1`, `G-04-A2` (`lint`, `typecheck`, `test`, `build`) и `G-04-A3` (`commands.security`).
5. После зелёных авто-проверок Оркестратор запускает независимых `code-reviewer` (`G-04-S1`) и `security-reviewer` (`G-04-S2`) в чистом контексте.
6. При наличии `blockers` — возвращает точный список замечаний нужному Dev-агенту (до `max_role_retries`, затем эскалация человеку).
7. При `PASS` всех гейтов Оркестратор автоматически переходит в `05-verify-ship` (без остановки человека).

---

## 4. Артефакты и интеграция с OpenSpec

| Артефакт | Путь | Назначение |
| --- | --- | --- |
| Код и автотесты | `<workspace_root>/**` | Реализация фичи и автотесты по `TC-*` в изолированном worktree |
| Прогресс задач | `openspec/changes/<slug>/tasks.md` | Отметки выполненных задач (`[x]`) |

- **Взаимодействие с OpenSpec:** режим `apply` через `adapters/openspec.md` (код строго в границах активного change).

---

## 5. Чек-лист готовности (Definition of Done)

- [ ] Все обязательные задачи в `tasks.md` выполнены и отмечены.
- [ ] Все автотесты по назначенным `TC-*` реализованы честно (без фиктивных моков) и проходят.
- [ ] Команды `lint`, `typecheck`, `test`, `security`, `build` из `pragmata.yaml` завершаются с `exit code 0`.
- [ ] Уборка выполнена: удалены временные/отладочные файлы, дампы и debug-выводы, остановлены локальные фоновые процессы, запущенные ради тестов.
- [ ] `code-reviewer` и `security-reviewer` вернули `blockers: 0`.

---

## 6. Жёсткие гейты (Hard Gates) и Human-in-the-Loop

> **Правило *Fail-Closed*:** переход к `05-verify-ship` **запрещён**, пока все гейты ниже не получат `PASS`.

| Gate ID | Тип | Блокирующее условие | Способ проверки / доказательство |
| --- | --- | --- | --- |
| `G-04-A1` | `automated` | Все обязательные задачи в `tasks.md` отмечены выполненными | Проверка `tasks.md` / скрипт |
| `G-04-A2` | `automated` | `lint`, `typecheck`, `test`, `build` каждого затронутого workspace зелёные | Вывод команд из `pragmata.yaml` (exit 0) |
| `G-04-A3` | `automated` | `commands.security`: нет утечки секретов и **новых** CVE от фичи (= жёсткий `FAIL`); предсуществующие CVE базового стека → `WARN (pre-existing)` с рекомендацией (список библиотек + причина) | Вывод `commands.security` + список рекомендаций |
| `G-04-S1` | `semantic` | `code-reviewer` (чистый контекст): `blockers == 0`, `TC-*` не ослаблены | Вердикт `code-reviewer` |
| `G-04-S2` | `semantic` | `security-reviewer` (чистый контекст): `blockers == 0` | Вердикт `security-reviewer` |

*(Human Gate на этой фазе отключён ради DX — человек подключается только при исчерпании `max_role_retries` или необходимости изменить утверждённый `TC-*` / контракт.)*

---

## 7. Переходы и обратная связь

- **Успешный переход:** `05-verify-ship`.
- **Возврат / эскалация:** если в процессе кодинга выяснилось, что утверждённый API-контракт или `TC-*` нереализуем/ошибочен — Dev-агент **не правит его самовольно**, а инициирует `feedback_to: 03-spec-design` через Оркестратор с подтверждением человека.
