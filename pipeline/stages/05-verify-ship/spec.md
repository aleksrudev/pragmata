---
id: "05-verify-ship"
name: "Верификация, Приёмка и OpenSpec Archive"
order: 5
contour: "feature"
profiles: ["full", "feature", "light"]
roles:
  - "qa-verifier"
reviewer:
  enabled: false                      # Сам qa-verifier выступает независимым верификатором в чистом контексте
  role: null
  block_on: "blocker"
openspec:
  enabled: true
  operations: ["validate", "archive"] # Свёртка дельт в openspec/specs/ после sync с base_branch и Human Gate 4
inputs:
  required:
    - "pragmata.yaml"
    - "openspec/changes/<slug>/state.yaml"
    - "openspec/changes/<slug>/proposal.md"
    - "openspec/changes/<slug>/specs/"
    - "openspec/changes/<slug>/test-plan.md"
    - "openspec/changes/<slug>/tasks.md"
  optional:
    - "openspec/changes/<slug>/ui-spec.md"
    - "workspaces.<id>.commands"
outputs:
  artifacts:
    - path: "openspec/changes/<slug>/verification-report.md"
      template: "templates/verification-report.md"
      mode: "create"                  # Traceability Matrix (100% TC-*) + результаты E2E/Contract + PR-сводка
    - path: "openspec/changes/archive/"
      template: "adapters/openspec.md"
      mode: "update"                  # После Human Gate 4: openspec archive (fold -> openspec/specs/)
hard_gates:
  on_fail: "block"
  automated:
    - id: "G-05-A1"
      description: "Полный прогон тестов (unit + integration + contract + E2E) успешен; прогнан commands.security (новые CVE от фичи = жёсткий FAIL; предсуществующие CVE базового стека = WARN с рекомендацией обновить библиотеки, списком и причиной для Human Gate 4)"
      check: "full_test_and_security_suite"
    - id: "G-05-A2"
      description: "Traceability Matrix в verification-report.md подтверждает 100% покрытие утверждённых TC-* со строгим статусом PASS (только реально выполненные тесты; любые оговорки вроде 'verified via code' / 'requires DB' = жёсткий FAIL)"
      check: "traceability_100_percent_pass"
    - id: "G-05-A3"
      description: "После Human Gate 4 и синхронизации с base_branch успешно выполнен официальный openspec archive (exit 0; ручной mv запрещён) и дерево git чистое"
      check: "openspec_archive_and_clean_git"
  semantic:
    - id: "G-05-S1"
      description: "qa-verifier в чистом контексте подтвердил соответствие реализации дельта-спекам OpenSpec, ui-spec.md (если фронт) и отсутствие open_blockers"
  human:
    required: true
    approval_focus:
      - "Traceability Matrix (100% утверждённых TC-* покрыты и PASS)"
      - "Сводка изменений (diff / PR-описание) и заметки по безопасности/регрессии"
      - "Разрешение на синхронизацию с develop, openspec archive и создание PR"
transitions:
  next: null                          # Завершение фичи (state.yaml -> archived)
  feedback_to: ["04-dev", "03-spec-design"]
---

# Фаза 05: Верификация, Приёмка и OpenSpec Archive (`05-verify-ship`)

## 1. Цель и границы

- **Цель:** провести независимую сквозную проверку фичи против утверждённых спецификаций и тест-кейсов `TC-*`, получить финальную приёмку человека, чисто свернуть дельты в `openspec/specs/` (`openspec archive`) и подготовить PR в `develop`.
- **Входит в scope:**
  - дописывание недостающих integration / contract / E2E-тестов (если не покрыты в `04-dev`);
  - построение **Traceability Matrix** (`TC-ID → реальный тест в коде → статус PASS/FAIL`);
  - проверка UI-состояний (`loading / empty / error / validation`) и базового a11y (если затронут фронт);
  - после **Human Gate 4**: синхронизация фичевых веток со свежим `base_branch` (`develop`), повторный быстрый прогон тестов, `openspec archive` (свёртка дельт в `openspec/specs/` и перенос change в `openspec/changes/archive/YYYY-MM-DD-<slug>/`), подготовка PR-сводки.
- **Вне scope (ограничения):**
  - самостоятельное исправление продуктового кода при найденных багах (найденные дефекты возвращаются в `04-dev` через `feedback_to`);
  - автоматический merge PR в `develop` / `main` без участия человека.

---

## 2. Роли и изоляция контекста

- **Исполнитель:** `roles/qa-verifier.md` — запускается в **чистом контексте** (не видел рассуждений `backend-dev` / `frontend-dev`), получает только спеки из `openspec/changes/<slug>/`, `test-plan.md`, `ui-spec.md` и доступ к worktree для запуска/написания проверочных тестов.

---

## 3. Процедура выполнения

1. Оркестратор проверяет, что `04-dev` имеет статус `completed` (все авто-гейты, `code-reviewer` и `security-reviewer` = `PASS`).
2. Запускает `qa-verifier`:
   - проверяет покрытие каждого `TC-*` из `test-plan.md` реальными автотестами;
   - при необходимости добавляет integration / contract / E2E-тесты;
   - прогоняет полный набор проверок (`G-05-A1`) и формирует `verification-report.md` с **Traceability Matrix** (`G-05-A2`, `G-05-S1`).
3. Если найден дефект или непокрытый `TC-*` → переход заблокирован, Оркестратор возвращает фичу в `04-dev` с точным списком проваленных `TC-*`.
4. При `PASS` (`G-05-A1`, `G-05-A2`, `G-05-S1`) Оркестратор выносит **Traceability Matrix**, резюме и **Gate Report** на **Human Gate 4** (вторая и финальная остановка человека на фичу).
5. После явного `approved` от человека Оркестратор выполняет финальную последовательность:
   - синхронизирует фичевые ветки из `feature.worktrees` со свежим `base_branch` (`develop`);
   - при необходимости обновляет проектные документы (`glossary.md` / `context-map.md`), если фича внесла согласованные изменения;
   - выполняет `openspec archive` через `adapters/openspec.md` (`G-05-A3`);
   - переводит `state.yaml` в `archived` и выдаёт готовую PR-сводку (и при `multi-repo` — список связанных PR по затронутым воркспейсам).

---

## 4. Артефакты и интеграция с OpenSpec

| Артефакт | Путь | Назначение |
| --- | --- | --- |
| Отчёт верификации | `openspec/changes/<slug>/verification-report.md` | Traceability Matrix (`TC-*`), результаты E2E/contract/security, PR-сводка |
| Архив OpenSpec | `openspec/changes/archive/YYYY-MM-DD-<slug>/` | Заархивированный change после свёртки дельт в `openspec/specs/` |

- **Взаимодействие с OpenSpec:** `validate` перед Human Gate 4 и `archive` **после** синхронизации с `develop` и одобрения человека (через `adapters/openspec.md`).

---

## 5. Чек-лист готовности (Definition of Done)

- [ ] 100% утверждённых `TC-*` из `test-plan.md` отражены в Traceability Matrix и имеют статус `PASS`.
- [ ] Полный прогон тестов и `commands.security` зелёный для всех `affected_workspaces`.
- [ ] Человек явно утвердил приёмку (`Human Gate 4`).
- [ ] Ветка синхронизирована с `develop`/`master`, выполнен `openspec archive` (дельты свёрнуты в `openspec/specs/`, активная папка `openspec/changes/<slug>/` перенесена в `archive/`), `state.yaml` переведён в `archived`.
- [ ] Уборка выполнена: нет untracked-мусора, временных тестовых файлов/логов и висящих фоновых процессов (`pragmata-check-gates.sh --check-clean-git`). После merge PR выполняется `.pragmata/scripts/pragmata-feature-cleanup.sh <slug> --delete-branch --commit-roadmap` (удаляет worktree и ветку, обновляет и коммитит статус `completed` в `docs/project/roadmap.yaml`).

---

## 6. Жёсткие гейты (Hard Gates) и Human-in-the-Loop

> **Правило *Fail-Closed*:** фича не может быть заархивирована и отправлена в PR, пока не пройдены все гейты ниже.

| Gate ID | Тип | Блокирующее условие | Способ проверки / доказательство |
| --- | --- | --- | --- |
| `G-05-A1` | `automated` | Полный набор тестов (unit/integration/contract/E2E) и `commands.security` зелёные | Вывод команд (exit 0) |
| `G-05-A2` | `automated` | Traceability Matrix в `verification-report.md`: 100% `TC-*` покрыты и `PASS` | Проверка матрицы / скрипт |
| `G-05-S1` | `semantic` | `qa-verifier` подтвердил соответствие дельта-спекам, `ui-spec.md` и отсутствие `open_blockers` | `verification-report.md` |
| `G-05-H1` | `human` | Финальная приёмка человеком (`state.yaml`: `approved`) | Явное подтверждение пользователя |
| `G-05-A3` | `automated` | После `sync develop`: `openspec archive` (exit 0), дерево git чистое | Вывод OpenSpec CLI + `git status` |

---

## 7. Переходы и обратная связь

- **Успешный переход:** фича завершена (`status: archived`), PR готов к ревью и merge в `develop`. После merge worktree можно безопасно удалить.
- **Возврат / эскалация:**
  - баг в реализации или непокрытый `TC-*` → `feedback_to: 04-dev`;
  - выявленная ошибка в самой спецификации или критериях приёмки → `feedback_to: 03-spec-design` (с согласованием человека).
