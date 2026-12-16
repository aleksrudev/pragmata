#!/usr/bin/env bash
# Pragmata DX Helper: безопасная уборка фичевого git worktree и слитой ветки после merge
# Работает на чистом bash (macOS / Linux) без внешних зависимостей.
#
# Использование:
#   .pragmata/scripts/pragmata-feature-cleanup.sh <feature-slug> [опции]
#
# Опции:
#   --base <branch>          Базовая ветка для проверки merge (по умолчанию: develop)
#   --worktrees-root <dir>   Корневая папка worktrees (по умолчанию: из pragmata.yaml или .worktrees)
#   --delete-branch          Удалить локальную ветку feature/<slug> (безопасно через -d, если слита)
#   --extra-repo <id:path>   Дополнительный git-репозиторий для multi-repo (можно указывать несколько раз)
#   --commit-roadmap         Автоматически закоммитить обновление docs/project/roadmap.yaml (только этот файл)
#   --skip-roadmap           Не обновлять статус фичи в docs/project/roadmap.yaml
#   --force                  Принудительно удалить worktree (и ветку через -D), даже при наличии правок

set -euo pipefail

usage() {
  sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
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
DELETE_BRANCH=false
COMMIT_ROADMAP=false
SKIP_ROADMAP=false
FORCE=false
EXTRA_REPOS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base) BASE_BRANCH="$2"; shift 2 ;;
    --worktrees-root) WORKTREES_ROOT="$2"; shift 2 ;;
    --delete-branch) DELETE_BRANCH=true; shift 1 ;;
    --extra-repo) EXTRA_REPOS+=("$2"); shift 2 ;;
    --commit-roadmap) COMMIT_ROADMAP=true; shift 1 ;;
    --skip-roadmap) SKIP_ROADMAP=true; shift 1 ;;
    --force) FORCE=true; shift 1 ;;
    *) echo "Неизвестная опция: $1" >&2; usage ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PRAGMATA_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

IS_ROOT_GIT=false
if REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" && [[ "$REPO_ROOT" != "$PRAGMATA_ROOT" ]]; then
  IS_ROOT_GIT=true
else
  REPO_ROOT="$(pwd)"
fi

PROJECT_NAME="$(basename "$REPO_ROOT")"
BRANCH="feature/${SLUG}"

# Читаем worktrees_root из pragmata.yaml, если не передан явно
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

if [[ "$WORKTREES_ROOT" = /* ]]; then
  WORKTREES_ABS="$WORKTREES_ROOT"
else
  WORKTREES_ABS="${REPO_ROOT}/${WORKTREES_ROOT}"
fi

cleanup_repo_worktree() {
  local repo_dir="$1"
  local wt_path="$2"
  local label="$3"

  if [[ -d "$wt_path" ]]; then
    # Останавливаем Docker Compose контейнеры этого worktree (если есть compose-файл и доступен docker)
    if command -v docker >/dev/null 2>&1; then
      local compose_file=""
      for cf in compose.yaml compose.yml docker-compose.yaml docker-compose.yml docker-compose.dev.yml; do
        if [[ -f "${wt_path}/${cf}" ]]; then
          compose_file="${wt_path}/${cf}"
          break
        fi
      done
      if [[ -n "$compose_file" ]]; then
        echo "==> [${label}] Останавливаю Docker-контейнеры worktree (${compose_file})"
        (cd "$wt_path" && docker compose -f "$compose_file" down --remove-orphans >/dev/null 2>&1) || true
      fi
    fi

    local dirty
    dirty="$(git -C "$wt_path" status --porcelain 2>/dev/null || true)"
    if [[ -n "$dirty" && "$FORCE" != "true" ]]; then
      echo "ОШИБКА [${label}]: в worktree '${wt_path}' есть незакоммиченные изменения или untracked-файлы!" >&2
      echo "$dirty" >&2
      echo "Закоммить/удали их вручную или передай --force." >&2
      exit 1
    fi

    echo "==> [${label}] Удаляю worktree: ${wt_path}"
    if [[ "$FORCE" == "true" ]]; then
      git -C "$repo_dir" worktree remove --force "$wt_path"
    else
      git -C "$repo_dir" worktree remove "$wt_path"
    fi
  else
    echo "==> [${label}] Worktree '${wt_path}' уже отсутствует, выполняю prune."
  fi

  git -C "$repo_dir" worktree prune

  if [[ "$DELETE_BRANCH" == "true" ]]; then
    if git -C "$repo_dir" rev-parse --verify "$BRANCH" >/dev/null 2>&1; then
      if [[ "$FORCE" == "true" ]]; then
        echo "==> [${label}] Принудительно удаляю ветку ${BRANCH} (-D)"
        git -C "$repo_dir" branch -D "$BRANCH"
      else
        echo "==> [${label}] Удаляю слитую ветку ${BRANCH} (-d)"
        git -C "$repo_dir" branch -d "$BRANCH"
      fi
    else
      echo "==> [${label}] Ветка ${BRANCH} уже отсутствует."
    fi
  fi
}

# Основной репозиторий (только если корень сам является git-репозиторием)
if [[ "$IS_ROOT_GIT" == "true" ]]; then
  if [[ "$WORKTREES_ABS" == "${REPO_ROOT}"/* ]]; then
    MAIN_WT_PATH="${WORKTREES_ABS}/${SLUG}"
  else
    MAIN_WT_PATH="${WORKTREES_ABS}/${PROJECT_NAME}-${SLUG}"
  fi
  cleanup_repo_worktree "$REPO_ROOT" "$MAIN_WT_PATH" "root"
fi

# Авто-чтение separate_repo воркспейсов из pragmata.yaml
PRAGMATA_CFG="${REPO_ROOT}/pragmata.yaml"
if [[ -f "$PRAGMATA_CFG" ]]; then
  while IFS='|' read -r ws_id ws_path; do
    [[ -z "$ws_id" || -z "$ws_path" ]] && continue
    already=false
    for existing in "${EXTRA_REPOS[@]:-}"; do
      [[ "${existing%%:*}" == "$ws_id" ]] && already=true
    done
    if [[ "$already" == "false" ]]; then
      EXTRA_REPOS+=("${ws_id}:${ws_path}")
    fi
  done < <(awk '
    function flush() {
      if (ws != "" && mode == "separate_repo" && path != "") {
        print ws "|" path
      }
    }
    /^workspaces:/ { in_ws=1; next }
    in_ws && /^[a-zA-Z0-9_-]+:/ { flush(); in_ws=0; ws=""; mode=""; path="" }
    in_ws && /^  [a-zA-Z0-9_-]+:[[:space:]]*$/ {
      flush()
      ws=$0; sub(/^[[:space:]]+/, "", ws); sub(/:.*/, "", ws)
      mode=""; path=""
      next
    }
    in_ws && ws != "" && /^    git_mode:/ {
      mode=$0; sub(/^[^:]*:[[:space:]]*/, "", mode); sub(/#.*/, "", mode); gsub(/^[[:space:]"]+|[[:space:]"]+$/, "", mode)
    }
    in_ws && ws != "" && /^    path:/ {
      path=$0; sub(/^[^:]*:[[:space:]]*/, "", path); sub(/#.*/, "", path); gsub(/^[[:space:]"]+|[[:space:]"]+$/, "", path)
    }
    END { flush() }
  ' "$PRAGMATA_CFG")
fi

# Дополнительные репозитории (multi-repo)
for entry in "${EXTRA_REPOS[@]:-}"; do
  [[ -z "$entry" ]] && continue
  ws_id="${entry%%:*}"
  ws_repo="${entry#*:}"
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
  # Если новый путь не найден, проверяем legacy-имя для обратной совместимости
  if [[ ! -d "$ws_wt_path" ]] && [[ -d "${WORKTREES_ABS}/${ws_repo_name}-${SLUG}" ]]; then
    ws_wt_path="${WORKTREES_ABS}/${ws_repo_name}-${SLUG}"
  fi
  cleanup_repo_worktree "$ws_repo_abs" "$ws_wt_path" "$ws_id"
done

# Если папка .worktrees пуста — аккуратно убираем её (опционально)
if [[ -d "$WORKTREES_ABS" ]] && [[ -z "$(ls -A "$WORKTREES_ABS" 2>/dev/null)" ]]; then
  rmdir "$WORKTREES_ABS" 2>/dev/null || true
fi

# Обновляем статус фичи на completed в docs/project/roadmap.yaml (без merge-конфликтов между параллельными ветками)
ROADMAP_FILE="${REPO_ROOT}/docs/project/roadmap.yaml"
if [[ "$SKIP_ROADMAP" != "true" ]] && [[ -f "$ROADMAP_FILE" ]] && grep -qE "slug:[[:space:]]*\"?${SLUG}\"?([[:space:]]|$)" "$ROADMAP_FILE"; then
  TMP_ROADMAP="$(mktemp)"
  if awk -v slug="$SLUG" '
    $0 ~ "slug:[[:space:]]*\"?" slug "\"?([[:space:]]|$)" { in_feat=1 }
    in_feat && /^[[:space:]]*-[[:space:]]*id:/ { in_feat=0 }
    in_feat && /^[[:space:]]*status:[[:space:]]*"?(planned|in_progress)"?/ {
      sub(/status:[[:space:]]*"?(planned|in_progress)"?/, "status: \"completed\"")
      in_feat=0
      changed=1
    }
    { print }
  ' "$ROADMAP_FILE" > "$TMP_ROADMAP"; then
    mv "$TMP_ROADMAP" "$ROADMAP_FILE"
    echo "==> Обновлён статус '${SLUG}' -> completed в docs/project/roadmap.yaml"
    if [[ "$COMMIT_ROADMAP" == "true" && "$IS_ROOT_GIT" == "true" ]]; then
      if ! git -C "$REPO_ROOT" diff --quiet -- docs/project/roadmap.yaml; then
        git -C "$REPO_ROOT" add docs/project/roadmap.yaml
        git -C "$REPO_ROOT" commit -m "chore(roadmap): mark ${SLUG} completed" -- docs/project/roadmap.yaml
        echo "==> Закоммичено обновление docs/project/roadmap.yaml"
      fi
    fi
  else
    rm -f "$TMP_ROADMAP"
  fi
fi

echo ""
echo "Уборка фичи '${SLUG}' завершена чисто."
