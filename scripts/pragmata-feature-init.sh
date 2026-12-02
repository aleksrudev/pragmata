#!/usr/bin/env bash
# Pragmata DX Helper: инициализация фичевой ветки, git worktree и openspec change
# Работает на чистом bash (macOS / Linux) без внешних зависимостей.
#
# Использование:
#   .pragmata/scripts/pragmata-feature-init.sh <feature-slug> [опции]
#
# Опции:
#   --base <branch>          Базовая ветка (по умолчанию: develop)
#   --worktrees-root <dir>   Корневая папка worktrees (по умолчанию: из pragmata.yaml или .worktrees)
#   --profile <profile>      Профиль запуска: full | feature | light (по умолчанию: feature)
#   --title <title>          Человекочитаемое название фичи
#   --workspaces <csv>       Затронутые воркспейсы, например: backend,frontend (по умолчанию: backend,frontend)
#   --extra-repo <id:path>   Дополнительный git-репозиторий для multi-repo (можно указывать несколько раз)

set -euo pipefail

usage() {
  sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
  exit 1
}

if [[ $# -lt 1 ]] || [[ "$1" == "-h" ]] || [[ "$1" == "--help" ]]; then
  usage
fi

SLUG="$1"
shift

if [[ ! "$SLUG" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
  echo "Ошибка: slug должен содержать только [a-z0-9-] (получено: '$SLUG')" >&2
  exit 1
fi

BASE_BRANCH="develop"
WORKTREES_ROOT=""
PROFILE="feature"
TITLE="$SLUG"
WORKSPACES_CSV="backend,frontend"
EXTRA_REPOS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base) BASE_BRANCH="$2"; shift 2 ;;
    --worktrees-root) WORKTREES_ROOT="$2"; shift 2 ;;
    --profile) PROFILE="$2"; shift 2 ;;
    --title) TITLE="$2"; shift 2 ;;
    --workspaces) WORKSPACES_CSV="$2"; shift 2 ;;
    --extra-repo) EXTRA_REPOS+=("$2"); shift 2 ;;
    *) echo "Неизвестная опция: $1" >&2; usage ;;
  esac
done

REPO_ROOT="$(git rev-parse --show-toplevel)"
PROJECT_NAME="$(basename "$REPO_ROOT")"
BRANCH="feature/${SLUG}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PRAGMATA_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
NOW_UTC="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

# Если --worktrees-root не передан явно — читаем worktrees_root из pragmata.yaml или используем .worktrees
if [[ -z "$WORKTREES_ROOT" ]]; then
  if [[ -f "${REPO_ROOT}/pragmata.yaml" ]]; then
    cfg_wt="$(awk -F: '/^[[:space:]]*worktrees_root:/ {
      val=$2; sub(/#.*/, "", val); gsub(/^[[:space:]"]+|[[:space:]"]+$/, "", val); print val; exit
    }' "${REPO_ROOT}/pragmata.yaml")"
    WORKTREES_ROOT="${cfg_wt:-.worktrees}"
  else
    WORKTREES_ROOT=".worktrees"
  fi
fi

# Преобразуем WORKTREES_ROOT в абсолютный путь
if [[ "$WORKTREES_ROOT" = /* ]]; then
  mkdir -p "$WORKTREES_ROOT"
  WORKTREES_ABS="$(cd "$WORKTREES_ROOT" && pwd)"
else
  mkdir -p "${REPO_ROOT}/${WORKTREES_ROOT}"
  WORKTREES_ABS="$(cd "${REPO_ROOT}/${WORKTREES_ROOT}" && pwd)"
fi

# Если worktrees внутри репозитория — проверяем, что папка добавлена в .gitignore
if [[ "$WORKTREES_ABS" == "${REPO_ROOT}"/* ]]; then
  if ! git -C "$REPO_ROOT" check-ignore -q "$WORKTREES_ABS" 2>/dev/null; then
    echo "⚠️  Внимание: '${WORKTREES_ROOT}/' находится внутри репозитория и НЕ добавлена в .gitignore!" >&2
    echo "   Добавь '${WORKTREES_ROOT}/' в .gitignore, чтобы git не видел worktree как untracked." >&2
  fi
  MAIN_WT_PATH="${WORKTREES_ABS}/${SLUG}"
else
  MAIN_WT_PATH="${WORKTREES_ABS}/${PROJECT_NAME}-${SLUG}"
fi

if ! git -C "$REPO_ROOT" rev-parse --verify "$BASE_BRANCH" >/dev/null 2>&1; then
  echo "Ошибка: базовая ветка '$BASE_BRANCH' не найдена в $REPO_ROOT" >&2
  exit 1
fi

echo "==> Создаю worktree для основного репозитория: ${MAIN_WT_PATH} (ветка ${BRANCH} от ${BASE_BRANCH})"
if git -C "$REPO_ROOT" rev-parse --verify "$BRANCH" >/dev/null 2>&1; then
  git -C "$REPO_ROOT" worktree add "$MAIN_WT_PATH" "$BRANCH"
else
  git -C "$REPO_ROOT" worktree add -b "$BRANCH" "$MAIN_WT_PATH" "$BASE_BRANCH"
fi

# Инициализация сабмодулей внутри нового worktree
if [[ -f "${MAIN_WT_PATH}/.gitmodules" ]]; then
  echo "==> Инициализирую git submodules в ${MAIN_WT_PATH}"
  git -C "$MAIN_WT_PATH" submodule update --init --recursive
fi

# Создание worktrees для дополнительных репозиториев (multi-repo)
WORKTREES_YAML="    root:\n      branch: \"${BRANCH}\"\n      path: \"${MAIN_WT_PATH}\""
for entry in "${EXTRA_REPOS[@]:-}"; do
  [[ -z "$entry" ]] && continue
  ws_id="${entry%%:*}"
  ws_repo="${entry#*:}"
  ws_repo_abs="$(cd "$ws_repo" && pwd)"
  ws_repo_name="$(basename "$ws_repo_abs")"
  ws_wt_path="${WORKTREES_ABS}/${ws_repo_name}-${SLUG}"

  echo "==> Создаю worktree для multi-repo workspace '${ws_id}': ${ws_wt_path}"
  if git -C "$ws_repo_abs" rev-parse --verify "$BRANCH" >/dev/null 2>&1; then
    git -C "$ws_repo_abs" worktree add "$ws_wt_path" "$BRANCH"
  else
    git -C "$ws_repo_abs" worktree add -b "$BRANCH" "$ws_wt_path" "$BASE_BRANCH"
  fi
  WORKTREES_YAML="${WORKTREES_YAML}\n    ${ws_id}:\n      branch: \"${BRANCH}\"\n      path: \"${ws_wt_path}\""
done

# Инициализация папки OpenSpec change и state.yaml
CHANGE_DIR="${MAIN_WT_PATH}/openspec/changes/${SLUG}"
mkdir -p "${CHANGE_DIR}/specs"

# Форматируем массив affected_workspaces для YAML
IFS=',' read -r -a WS_ARR <<< "$WORKSPACES_CSV"
WS_YAML_ITEMS=""
for w in "${WS_ARR[@]}"; do
  w_trimmed="$(echo "$w" | xargs)"
  [[ -z "$w_trimmed" ]] && continue
  if [[ -n "$WS_YAML_ITEMS" ]]; then
    WS_YAML_ITEMS="${WS_YAML_ITEMS}, \"${w_trimmed}\""
  else
    WS_YAML_ITEMS="\"${w_trimmed}\""
  fi
done

STATE_FILE="${CHANGE_DIR}/state.yaml"
if [[ -f "$STATE_FILE" ]]; then
  echo "==> Файл ${STATE_FILE} уже существует, пропускаю генерацию."
else
  cat > "$STATE_FILE" <<EOF
schema_version: 1

contour: "feature"
profile: "${PROFILE}"

project:
  name: "${PROJECT_NAME}"
  base_branch: "${BASE_BRANCH}"

feature:
  slug: "${SLUG}"
  title: "${TITLE}"
  roadmap_ref: null
  branch: "${BRANCH}"
  openspec_change: "openspec/changes/${SLUG}"
  affected_workspaces: [${WS_YAML_ITEMS}]
  worktrees:
$(printf "%b" "$WORKTREES_YAML")

status: "in_progress"
current_stage: "03-spec-design"
updated_at: "${NOW_UTC}"

open_blockers: []

stages:
  03-spec-design:
    status: "in_progress"
    attempts: 0
    started_at: "${NOW_UTC}"
    completed_at: null
    artifacts: []
    review:
      reviewer_role: "spec-arch-reviewer"
      status: "pending"
      blockers: []
      suggestions: []
    gates:
      automated: []
      semantic: []
      human:
        required: true
        status: "pending"
        approved_at: null
        note: null
    feedback_history: []

  04-dev:
    status: "pending"
    attempts: 0
    started_at: null
    completed_at: null
    artifacts: []
    review:
      reviewer_role: "code-reviewer+security-reviewer"
      status: "pending"
      blockers: []
      suggestions: []
    gates:
      automated: []
      semantic: []
      human:
        required: false
        status: "pending"
        approved_at: null
        note: null
    feedback_history: []

  05-verify-ship:
    status: "pending"
    attempts: 0
    started_at: null
    completed_at: null
    artifacts: []
    review:
      reviewer_role: null
      status: "skipped"
      blockers: []
      suggestions: []
    gates:
      automated: []
      semantic: []
      human:
        required: true
        status: "pending"
        approved_at: null
        note: null
    feedback_history: []

history:
  - timestamp: "${NOW_UTC}"
    event: "feature_initialized"
    stage: "03-spec-design"
    actor: "pragmata-feature-init"
    note: "Создан worktree (${MAIN_WT_PATH}) и инициализирован openspec/changes/${SLUG}"
EOF
  echo "==> Создан ${STATE_FILE}"
fi

echo ""
echo "Готово! Фича '${SLUG}' инициализирована:"
echo "  Worktree: ${MAIN_WT_PATH}"
echo "  Ветка:    ${BRANCH}"
echo "  State:    ${STATE_FILE}"
echo "  Дальше:   перейди в worktree и запусти Оркестратор Pragmata (фаза 03-spec-design)."
