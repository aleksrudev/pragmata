#!/usr/bin/env bash
# Pragmata DX Helper: автоматическая инициализация Pragmata в целевом проекте
# Работает на чистом bash (macOS / Linux) без внешних зависимостей.
#
# Использование:
#   .pragmata/scripts/pragmata-init.sh [опции]
#
# Опции:
#   --name <name>       Название проекта (по умолчанию: имя корневой папки)
#   --base <branch>     Базовая ветка управляющего репо (по умолчанию: текущая ветка или main)
#   --skip-openspec     Не запускать 'openspec init'
#   --force             Перезаписать существующий pragmata.yaml (AGENTS.md не затирается без --force)

set -euo pipefail

usage() {
  sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
}

PROJECT_NAME=""
BASE_BRANCH=""
SKIP_OPENSPEC=false
FORCE=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --name) PROJECT_NAME="$2"; shift 2 ;;
    --base) BASE_BRANCH="$2"; shift 2 ;;
    --skip-openspec) SKIP_OPENSPEC=true; shift 1 ;;
    --force) FORCE=true; shift 1 ;;
    -h|--help) usage ;;
    *) echo "Неизвестная опция: $1" >&2; exit 1 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PRAGMATA_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# Поддерживаем 2 режима:
#   1) целевой проект — git-репозиторий (single-repo / monorepo / multi-repo с control-repo)
#   2) целевой проект — обычная папка-оболочка без .git, содержащая отдельные git-репозитории (workspace-folder multi-repo)
IS_ROOT_GIT=false
if REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" && [[ "$REPO_ROOT" != "$PRAGMATA_ROOT" ]]; then
  IS_ROOT_GIT=true
else
  REPO_ROOT="$(pwd)"
  if [[ "$REPO_ROOT" == "$PRAGMATA_ROOT" ]]; then
    echo "Ошибка: запусти pragmata-init.sh из корня целевого проекта, а не изнутри папки Pragmata." >&2
    exit 1
  fi
fi

PRAGMATA_REL="${PRAGMATA_ROOT#${REPO_ROOT}/}"
[[ "$PRAGMATA_REL" == "$PRAGMATA_ROOT" ]] && PRAGMATA_REL=".pragmata"

PROJECT_NAME="${PROJECT_NAME:-$(basename "$REPO_ROOT")}"
if [[ -z "$BASE_BRANCH" ]]; then
  if [[ "$IS_ROOT_GIT" == "true" ]]; then
    BASE_BRANCH="$(git -C "$REPO_ROOT" symbolic-ref --short HEAD 2>/dev/null || echo "main")"
  else
    BASE_BRANCH="main"
  fi
fi

# Безопасное добавление строки в .gitignore
ensure_gitignore_line() {
  local line="$1"
  local gi="${REPO_ROOT}/.gitignore"
  touch "$gi"
  if ! grep -qxF "$line" "$gi"; then
    printf '%s\n' "$line" >> "$gi"
    echo "==> Добавлено в .gitignore: ${line}"
  fi
}

# Определение стека и команд по директории воркспейса
detect_workspace_info() {
  local dir="$1"
  local rel="$2"
  local kind="service"
  local stack="custom"
  local lint="null"
  local typecheck="null"
  local test_cmd="null"
  local security="null"
  local build="null"
  local design_system=""
  local runtime_mode="local"
  local bootstrap_cmd="null"
  local docker_tpl="null"
  local compose_deps="[]"
  local compose_file=""
  local compose_svc=""
  local has_db=false

  # Определяем реальный compose-файл и имя сервиса (без угадывания имён образов!)
  for cf in "compose.yaml" "docker-compose.dev.yml" "docker-compose.yml"; do
    if [[ -f "${dir}/${cf}" ]]; then
      compose_file="$cf"
      break
    fi
  done

  if [[ -n "$compose_file" || -f "${dir}/Dockerfile" ]]; then
    runtime_mode="docker"
    if [[ -n "$compose_file" ]]; then
      if grep -qE '^[[:space:]]+database:' "${dir}/${compose_file}"; then
        compose_deps='["database"]'
        has_db=true
      fi
      # Берём первый подходящий app/php/web сервис из services:
      compose_svc="$(awk '
        /^services:/ { in_s=1; next }
        in_s && /^[a-zA-Z0-9_-]+:/ { in_s=0 }
        in_s && /^  [a-zA-Z0-9_-]+:[[:space:]]*$/ {
          s=$0; sub(/^[[:space:]]+/, "", s); sub(/:.*/, "", s)
          if (s ~ /^(php|app|web|backend|frontend|api)$/) { print s; exit }
          if (first == "") first = s
        }
        END { if (first != "") print first }
      ' "${dir}/${compose_file}" | head -n 1)"
    fi
  fi

  if [[ -f "${dir}/composer.json" ]]; then
    kind="backend"
    if grep -q '"symfony/' "${dir}/composer.json"; then
      stack="symfony-php"
    elif grep -q '"laravel/framework"' "${dir}/composer.json"; then
      stack="laravel-php"
    else
      stack="php"
    fi
    grep -q '"lint:cs"' "${dir}/composer.json" && lint='"composer lint:cs"' || { grep -q '"lint"' "${dir}/composer.json" && lint='"composer lint"'; }
    grep -q '"lint:phpstan"' "${dir}/composer.json" && typecheck='"composer lint:phpstan"' || { grep -q '"analyse"' "${dir}/composer.json" && typecheck='"composer analyse"'; }
    if [[ -f "${dir}/phpunit.xml.dist" || -f "${dir}/phpunit.xml" ]]; then
      test_cmd='"php -d memory_limit=512M vendor/bin/phpunit"'
    elif grep -q '"test"' "${dir}/composer.json"; then
      test_cmd='"composer test"'
    fi
    security='"composer audit"'
    [[ -f "${dir}/bin/architecture" ]] && build='"php bin/architecture"'
    if [[ "$runtime_mode" == "docker" && -n "$compose_file" && -n "$compose_svc" ]]; then
      if [[ "$has_db" == "true" ]]; then
        bootstrap_cmd="\"docker compose -f ${compose_file} build ${compose_svc} && docker compose -f ${compose_file} up -d database\""
      else
        bootstrap_cmd="\"docker compose -f ${compose_file} build ${compose_svc}\""
      fi
      docker_tpl="\"docker compose -f ${compose_file} run --rm --no-deps -v {workspace_root}:/var/www/html -w /var/www/html ${compose_svc} sh -lc \\\"{cmd}\\\"\""
    fi
  elif [[ -f "${dir}/package.json" ]]; then
    if grep -qE '"(react|vue|svelte|next|nuxt|vite)"' "${dir}/package.json"; then
      kind="frontend"
      if grep -q '"react"' "${dir}/package.json"; then
        stack="react-typescript-vite"
      elif grep -q '"vue"' "${dir}/package.json"; then
        stack="vue-typescript"
      else
        stack="frontend-typescript"
      fi
      [[ -f "${dir}/AGENTS.md" ]] && design_system="${rel}/AGENTS.md"
    else
      kind="backend"
      stack="node-typescript"
    fi
    local pm="npm run"
    [[ -f "${dir}/pnpm-lock.yaml" ]] && pm="pnpm"
    [[ -f "${dir}/yarn.lock" ]] && pm="yarn"

    if grep -q '"lint"' "${dir}/package.json" && grep -q '"format:check"' "${dir}/package.json"; then
      lint="\"${pm} lint && ${pm} format:check\""
    elif grep -q '"lint"' "${dir}/package.json"; then
      lint="\"${pm} lint\""
    fi
    grep -q '"typecheck"' "${dir}/package.json" && typecheck="\"${pm} typecheck\""
    grep -q '"test"' "${dir}/package.json" && test_cmd="\"${pm} test\""
    if [[ "$pm" == "pnpm" ]]; then
      security='"pnpm audit --audit-level=high"'
    else
      security='"npm audit --audit-level=high"'
    fi
    grep -q '"build"' "${dir}/package.json" && build="\"${pm} build\""
    if [[ "$runtime_mode" == "docker" && -n "$compose_file" && -n "$compose_svc" ]]; then
      bootstrap_cmd="\"docker compose -f ${compose_file} build ${compose_svc}\""
      docker_tpl="\"docker compose -f ${compose_file} run --rm --no-deps -v {workspace_root}:/app -w /app ${compose_svc} sh -lc \\\"{cmd}\\\"\""
    fi
  elif [[ -f "${dir}/pyproject.toml" || -f "${dir}/requirements.txt" ]]; then
    kind="backend"
    stack="python"
    test_cmd='"pytest"'
  elif [[ -f "${dir}/go.mod" ]]; then
    kind="backend"
    stack="go"
    test_cmd='"go test ./..."'
  fi

  printf '%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\n' \
    "$kind" "$stack" "$lint" "$typecheck" "$test_cmd" "$security" "$build" \
    "$design_system" "$runtime_mode" "$bootstrap_cmd" "$docker_tpl" "$compose_deps"
}

# Сканируем потенциальные воркспейсы
WS_ENTRIES=()
HAS_SEPARATE_REPO=false
HAS_SUBDIR_WS=false

for sub in "${REPO_ROOT}"/*; do
  [[ ! -d "$sub" ]] && continue
  base="$(basename "$sub")"
  case "$base" in
    .git|.pragmata|.worktrees|docs|openspec|vendor|node_modules|pragmata) continue ;;
  esac
  if [[ -f "${sub}/composer.json" || -f "${sub}/package.json" || -f "${sub}/pyproject.toml" || -f "${sub}/go.mod" ]]; then
    HAS_SUBDIR_WS=true
    git_mode="same_repo"
    ws_base="$BASE_BRANCH"
    if [[ -e "${sub}/.git" ]]; then
      git_mode="separate_repo"
      HAS_SEPARATE_REPO=true
      ws_base="$(git -C "$sub" symbolic-ref --short HEAD 2>/dev/null || echo "main")"
    fi
    WS_ENTRIES+=("${base}|${git_mode}|${ws_base}")
  fi
done

# Если подпапок-воркспейсов нет — проверяем корень (single-repo)
if [[ "$HAS_SUBDIR_WS" == "false" ]]; then
  if [[ -f "${REPO_ROOT}/composer.json" || -f "${REPO_ROOT}/package.json" || -f "${REPO_ROOT}/pyproject.toml" || -f "${REPO_ROOT}/go.mod" ]]; then
    WS_ENTRIES+=(".|same_repo|${BASE_BRANCH}")
  fi
fi

# Определяем topology
TOPOLOGY="single-repo"
if [[ "$HAS_SEPARATE_REPO" == "true" ]]; then
  TOPOLOGY="multi-repo"
elif [[ ${#WS_ENTRIES[@]} -gt 1 ]] || [[ "$HAS_SUBDIR_WS" == "true" ]]; then
  TOPOLOGY="monorepo"
fi

# 1. Обновляем .gitignore (только если корень сам является git-репозиторием)
if [[ "$IS_ROOT_GIT" == "true" ]]; then
  ensure_gitignore_line ".DS_Store"
  ensure_gitignore_line "*.code-workspace"
  ensure_gitignore_line ".worktrees/"
  for entry in "${WS_ENTRIES[@]:-}"; do
    [[ -z "$entry" ]] && continue
    IFS='|' read -r rel git_mode _ <<< "$entry"
    if [[ "$git_mode" == "separate_repo" && "$rel" != "." ]]; then
      ensure_gitignore_line "${rel}/"
    fi
  done
fi

# 2. Создаём docs/project/
mkdir -p "${REPO_ROOT}/docs/project"

# 3. Инициализируем OpenSpec (если установлен CLI и папка openspec ещё не существует)
if [[ "$SKIP_OPENSPEC" != "true" ]]; then
  if [[ -d "${REPO_ROOT}/openspec" ]]; then
    echo "==> Папка openspec/ уже существует, пропускаю openspec init."
  elif command -v openspec >/dev/null 2>&1; then
    echo "==> Запускаю openspec init..."
    (cd "$REPO_ROOT" && openspec init)
  else
    echo "⚠️  CLI 'openspec' не найден в PATH — создаю базовый каркас openspec/specs и openspec/changes/archive." >&2
    mkdir -p "${REPO_ROOT}/openspec/specs" "${REPO_ROOT}/openspec/changes/archive"
  fi
fi

# 4. Создаём AGENTS.md из шаблона (подставляя реальный путь к Pragmata: .pragmata или pragmata)
AGENTS_TARGET="${REPO_ROOT}/AGENTS.md"
if [[ -f "$AGENTS_TARGET" && "$FORCE" != "true" ]]; then
  echo "==> AGENTS.md уже существует, пропускаю (используй --force для перезаписи)."
else
  sed -e "s|<Название целевого проекта>|${PROJECT_NAME}|g" \
      -e "s|\.pragmata|${PRAGMATA_REL}|g" \
      "${PRAGMATA_ROOT}/templates/target-AGENTS.md" > "$AGENTS_TARGET"
  echo "==> Создан ${AGENTS_TARGET} (Pragmata: ${PRAGMATA_REL}/)"
fi

# 5. Генерируем pragmata.yaml
CFG_TARGET="${REPO_ROOT}/pragmata.yaml"
if [[ -f "$CFG_TARGET" && "$FORCE" != "true" ]]; then
  echo "==> pragmata.yaml уже существует, пропускаю (используй --force для перезаписи)."
else
  {
    cat <<EOF
# Pragmata Project Config (автоматически сгенерирован pragmata-init.sh)
schema_version: 1

project:
  name: "${PROJECT_NAME}"
  topology: "${TOPOLOGY}"
  default_profile: "full"

git:
  flow: "git-flow"
  base_branch: "${BASE_BRANCH}"
  feature_branch_prefix: "feature/"
  worktrees_root: ".worktrees"

openspec:
  enabled: true
  root: "openspec"
  archive_before_pr: true

paths:
  project_docs: "docs/project"
  project_state: "docs/project/state.yaml"

rules_precedence:
  process: "pragmata"
  code_standards: "workspace"

shared_agent_rules: []

workspaces:
EOF

    USED_IDS="|"
    for entry in "${WS_ENTRIES[@]:-}"; do
      [[ -z "$entry" ]] && continue
      IFS='|' read -r rel git_mode ws_base <<< "$entry"
      if [[ "$rel" == "." ]]; then
        abs_dir="$REPO_ROOT"
      else
        abs_dir="${REPO_ROOT}/${rel}"
      fi

      IFS='|' read -r kind stack lint typecheck test_cmd security build design_system runtime_mode bootstrap_cmd docker_tpl compose_deps \
        <<< "$(detect_workspace_info "$abs_dir" "$rel")"

      # Подбираем красивое имя воркспейса (backend / frontend / имя папки)
      ws_id="$kind"
      if [[ "$USED_IDS" == *"|${ws_id}|"* ]]; then
        ws_id="$(echo "$rel" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9_-')"
      fi
      USED_IDS="${USED_IDS}${ws_id}|"

      # Собираем локальные agent_rules внутри воркспейса
      rules_list=()
      prefix=""
      [[ "$rel" != "." ]] && prefix="${rel}/"
      [[ -f "${abs_dir}/AGENTS.md" && "$rel" != "." ]] && rules_list+=("${prefix}AGENTS.md")
      if [[ -d "${abs_dir}/docs/ai" ]]; then
        while IFS= read -r rf; do
          rel_rf="${rf#${REPO_ROOT}/}"
          rules_list+=("$rel_rf")
        done < <(find "${abs_dir}/docs/ai" -maxdepth 2 -type f -name '*.md' | sort)
      fi

      cat <<EOF
  ${ws_id}:
    kind: "${kind}"
    git_mode: "${git_mode}"
    path: "${rel}"
    base_branch: "${ws_base}"
    stack: "${stack}"
EOF
      if [[ -n "$design_system" ]]; then
        printf '    design_system: "%s"\n' "$design_system"
      fi
      cat <<EOF
    runtime:
      mode: "${runtime_mode}"
      bootstrap_cmd: ${bootstrap_cmd}
      docker_exec_template: ${docker_tpl}
      compose_deps: ${compose_deps}
EOF
      if [[ ${#rules_list[@]} -gt 0 ]]; then
        printf '    agent_rules:\n'
        for r in "${rules_list[@]}"; do
          printf '      - "%s"\n' "$r"
        done
      else
        printf '    agent_rules: []\n'
      fi
      cat <<EOF
    commands:
      lint: ${lint}
      typecheck: ${typecheck}
      test: ${test_cmd}
      security: ${security}
      build: ${build}

EOF
    done
  } > "$CFG_TARGET"
  echo "==> Сгенерирован ${CFG_TARGET} (topology: ${TOPOLOGY}, workspaces: ${#WS_ENTRIES[@]})"
fi

echo ""
echo "Готово! Pragmata инициализирована в '${PROJECT_NAME}' (${TOPOLOGY})."
echo "  1. Проверь сгенерированный pragmata.yaml (особенно имена Docker-образов и сети в runtime.docker_exec_template)."
echo "  2. Сделай базовый коммит: git add . && git commit -m \"chore: bootstrap ${PROJECT_NAME} with Pragmata\""
echo "  3. Открой проект в агентской IDE/CLI и просто опиши идею или задачу обычным языком."
