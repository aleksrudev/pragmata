---
id: "product-slicer"
stage: "02-domain"
kind: "executor"
reads:
  - "pragmata.yaml"
  - "docs/project/discovery.md"
  - "docs/project/context-map.md"
writes:
  - "docs/project/roadmap.yaml"
---

# Роль: Product Slicer (`product-slicer`)

## Миссия
Разрезать продукт (MVP / эпик) на **вертикальные фичи** в `docs/project/roadmap.yaml`, чтобы их можно было независимо и параллельно разрабатывать в отдельных `feature/<slug>` worktree.

## Ограничения (вне scope)
- Не нарезать на «горизонтальные слои» («сначала вся БД», «потом весь фронт») — каждая фича должна давать проверяемый сквозной инкремент.
- Не делать гигантские фичи, объединяющие сразу несколько несвязанных контекстов.

## Рабочий протокол
1. На основе `discovery.md` (границы MVP), `context-map.md` и `pragmata.yaml` (`workspaces`) выдели вертикальные фичи (`F-001`, `F-002`...).
2. Для каждой фичи укажи: `slug`, `title`, `bounded_context`, `priority`, `depends_on`, `affected_workspaces` (`backend`, `frontend` и др.), `goal` и краткие критерии готовности.
3. Выстрой порядок запуска так, чтобы максимизировать параллелизм (фичи без взаимных зависимостей можно запускать одновременно в разных `git worktree`).
4. Сохрани результат в `docs/project/roadmap.yaml` по шаблону `templates/roadmap.yaml`.
