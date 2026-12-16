#!/usr/bin/env bash
# Pragmata DX Helper: инициализация фичевой ветки, git worktree и openspec change
# Работает на чистом bash (macOS / Linux) без внешних зависимостей.
#
# Использование:
#   .pragmata/scripts/pragmata-feature-init.sh <feature-slug> [опции]
#
# Опции:
#   --base <branch>          Базовая ветка (по умолчанию: из pragmata.yaml или develop)
#   --worktrees-root <dir>   Корневая папка worktrees (по умолчанию: из pragmata.yaml или .worktrees)
#   --profile <profile>      Профиль запуска: full | feature | light (по умолчанию: feature)
#   --title <title>          Человекочитаемое название фичи
#   --workspaces <csv>       Затронутые воркспейсы (по умолчанию: все из pragmata.yaml или backend,frontend)
#   --extra-repo <id:path>   Дополнительный git-репозиторий для multi-repo (дополняет авто-чтение separate_repo из pragmata.yaml)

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

BASE_BRANCH=""
WORKTREES_ROOT=""
PROFILE="feature"
TITLE="$SLUG"
WORKSPACES_CSV=""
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

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PRAGMATA_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
NOW_UTC="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

IS_ROOT_GIT=false
if REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" && [[ "$REPO_ROOT" != "$PRAGMATA_ROOT" ]]; then
  IS_ROOT_GIT=true
else
  REPO_ROOT="$(pwd)"
fi

PROJECT_NAME="$(basename "$REPO_ROOT")"
BRANCH="feature/${SLUG}"

# Читаем значения по умолчанию из pragmata.yaml, если не переданы явно
PRAGMATA_CFG="${REPO_ROOT}/pragmata.yaml"

if [[ -z "$BASE_BRANCH" ]]; then
  if [[ -f "$PRAGMATA_CFG" ]]; then
    cfg_base="$(awk '
      /^git:/ { in_git=1; next }
      in_git && /^[a-zA-Z0-9_-]+:/ { in_git=0 }
      in_git && /^[[:space:]]+base_branch:/ {
        sub(/^[^:]*:[[:space:]]*/, ""); sub(/#.*/, ""); gsub(/^[[:space:]"]+|[[:space:]"]+$/, ""); print; exit
      }
    ' "$PRAGMATA_CFG")"
    BASE_BRANCH="${cfg_base:-develop}"
  else
    BASE_BRANCH="develop"
  fi
fi

if [[ -z "$WORKTREES_ROOT" ]]; then
  if [[ -f "$PRAGMATA_CFG" ]]; then
    cfg_wt="$(awk -F: '/^[[:space:]]*worktrees_root:/ {
      val=$2; sub(/#.*/, "", val); gsub(/^[[:space:]"]+|[[:space:]"]+$/, "", val); print val; exit
    }' "$PRAGMATA_CFG")"
    WORKTREES_ROOT="${cfg_wt:-.worktrees}"
  else
    WORKTREES_ROOT=".worktrees"
  fi
fi

if [[ -z "$WORKSPACES_CSV" ]]; then
  if [[ -f "$PRAGMATA_CFG" ]]; then
    cfg_ws="$(awk '
      /^workspaces:/ { in_ws=1; next }
      in_ws && /^[a-zA-Z0-9_-]+:/ { in_ws=0 }
      in_ws && /^  [a-zA-Z0-9_-]+:[[:space:]]*$/ {
        sub(/^[[:space:]]+/, ""); sub(/:.*/, "");
        out = (out == "" ? $0 : out "," $0)
      }
      END { print out }
    ' "$PRAGMATA_CFG")"
    WORKSPACES_CSV="${cfg_ws:-backend,frontend}"
  else
    WORKSPACES_CSV="backend,frontend"
  fi
fi

# Авто-чтение separate_repo воркспейсов из pragmata.yaml (только тех, что входят в WORKSPACES_CSV)
if [[ -f "$PRAGMATA_CFG" ]]; then
  while IFS='|' read -r ws_id ws_path ws_base; do
    [[ -z "$ws_id" || -z "$ws_path" ]] && continue
    # Проверяем, входит ли ws_id в WORKSPACES_CSV
    if [[ ",${WORKSPACES_CSV}," == *",${ws_id},"* ]] || [[ ",$(echo "$WORKSPACES_CSV" | tr -d ' ')," == *",${ws_id},"* ]]; then
      # Не дублируем, если уже передано через --extra-repo
      already=false
      for existing in "${EXTRA_REPOS[@]:-}"; do
        [[ "${existing%%:*}" == "$ws_id" ]] && already=true
      done
      if [[ "$already" == "false" ]]; then
        EXTRA_REPOS+=("${ws_id}:${ws_path}:${ws_base}")
      fi
    fi
  done < <(awk '
    function flush() {
      if (ws != "" && mode == "separate_repo" && path != "") {
        print ws "|" path "|" base
      }
    }
    /^workspaces:/ { in_ws=1; next }
    in_ws && /^[a-zA-Z0-9_-]+:/ { flush(); in_ws=0; ws=""; mode=""; path=""; base="" }
    in_ws && /^  [a-zA-Z0-9_-]+:[[:space:]]*$/ {
      flush()
      ws=$0; sub(/^[[:space:]]+/, "", ws); sub(/:.*/, "", ws)
      mode=""; path=""; base=""
      next
    }
    in_ws && ws != "" && /^    git_mode:/ {
      mode=$0; sub(/^[^:]*:[[:space:]]*/, "", mode); sub(/#.*/, "", mode); gsub(/^[[:space:]"]+|[[:space:]"]+$/, "", mode)
    }
    in_ws && ws != "" && /^    path:/ {
      path=$0; sub(/^[^:]*:[[:space:]]*/, "", path); sub(/#.*/, "", path); gsub(/^[[:space:]"]+|[[:space:]"]+$/, "", path)
    }
    in_ws && ws != "" && /^    base_branch:/ {
      base=$0; sub(/^[^:]*:[[:space:]]*/, "", base); sub(/#.*/, "", base); gsub(/^[[:space:]"]+|[[:space:]"]+$/, "", base)
    }
    END { flush() }
  ' "$PRAGMATA_CFG")
fi

# Преобразуем WORKTREES_ROOT в абсолютный путь
if [[ "$WORKTREES_ROOT" = /* ]]; then
  mkdir -p "$WORKTREES_ROOT"
  WORKTREES_ABS="$(cd "$WORKTREES_ROOT" && pwd)"
else
  mkdir -p "${REPO_ROOT}/${WORKTREES_ROOT}"
  WORKTREES_ABS="$(cd "${REPO_ROOT}/${WORKTREES_ROOT}" && pwd)"
fi

# Если worktrees внутри корня git-репозитория — проверяем .gitignore
if [[ "$WORKTREES_ABS" == "${REPO_ROOT}"/* ]]; then
  if [[ "$IS_ROOT_GIT" == "true" ]] && ! git -C "$REPO_ROOT" check-ignore -q "$WORKTREES_ABS" 2>/dev/null; then
    echo "⚠️  Внимание: '${WORKTREES_ROOT}/' находится внутри репозитория и НЕ добавлена в .gitignore!" >&2
    echo "   Добавь '${WORKTREES_ROOT}/' в .gitignore, чтобы git не видел worktree как untracked." >&2
  fi
  MAIN_WT_PATH="${WORKTREES_ABS}/${SLUG}"
else
  MAIN_WT_PATH="${WORKTREES_ABS}/${PROJECT_NAME}-${SLUG}"
fi

WORKTREES_YAML=""
if [[ "$IS_ROOT_GIT" == "true" ]]; then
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

  WORKTREES_YAML="    root:\n      branch: \"${BRANCH}\"\n      path: \"${MAIN_WT_PATH}\""
  CHANGE_BASE_DIR="${MAIN_WT_PATH}"
else
  echo "==> Корень '${REPO_ROOT}' не является git-репозиторием (режим workspace-folder multi-repo): worktrees создаются только в separate_repo воркспейсах."
  CHANGE_BASE_DIR="${REPO_ROOT}"
fi

# Создание worktrees для дополнительных репозиториев (multi-repo: авто из pragmata.yaml + --extra-repo)
for entry in "${EXTRA_REPOS[@]:-}"; do
  [[ -z "$entry" ]] && continue
  IFS=':' read -r ws_id ws_repo ws_base <<< "$entry"
  ws_base="${ws_base:-$BASE_BRANCH}"
  if [[ "$ws_repo" = /* ]]; then
    ws_repo_abs="$(cd "$ws_repo" && pwd)"
  else
    ws_repo_abs="$(cd "${REPO_ROOT}/${ws_repo}" && pwd)"
  fi
  ws_repo_name="$(basename "$ws_repo_abs")"
  if [[ "$WORKTREES_ABS" == "${REPO_ROOT}"/* ]]; then
    ws_wt_path="${WORKTREES_ABS}/${SLUG}-${ws_id}"
  else
    ws_wt_path="${WORKTREES_ABS}/${ws_repo_name}-${SLUG}"
  fi

  if ! git -C "$ws_repo_abs" rev-parse --verify "$ws_base" >/dev/null 2>&1; then
    echo "Ошибка [${ws_id}]: базовая ветка '${ws_base}' не найдена в ${ws_repo_abs}" >&2
    exit 1
  fi

  echo "==> Создаю worktree для multi-repo workspace '${ws_id}': ${ws_wt_path} (ветка ${BRANCH} от ${ws_base})"
  if git -C "$ws_repo_abs" rev-parse --verify "$BRANCH" >/dev/null 2>&1; then
    git -C "$ws_repo_abs" worktree add "$ws_wt_path" "$BRANCH"
  else
    git -C "$ws_repo_abs" worktree add -b "$BRANCH" "$ws_wt_path" "$ws_base"
  fi
  if [[ -n "$WORKTREES_YAML" ]]; then
    WORKTREES_YAML="${WORKTREES_YAML}\n    ${ws_id}:\n      branch: \"${BRANCH}\"\n      path: \"${ws_wt_path}\""
  else
    WORKTREES_YAML="    ${ws_id}:\n      branch: \"${BRANCH}\"\n      path: \"${ws_wt_path}\""
  fi
done

# Инициализация папки OpenSpec change и state.yaml
CHANGE_DIR="${CHANGE_BASE_DIR}/openspec/changes/${SLUG}"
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
    note: "Инициализированы worktrees и openspec/changes/${SLUG} (база: ${CHANGE_BASE_DIR})"
EOF
  echo "==> Создан ${STATE_FILE}"
fi

echo ""
echo "Готово! Фича '${SLUG}' инициализирована:"
echo "  Change:   ${CHANGE_DIR}"
echo "  Ветка:    ${BRANCH}"
echo "  State:    ${STATE_FILE}"
echo "  Дальше:   запусти Оркестратор Pragmata (фаза 03-spec-design)."
