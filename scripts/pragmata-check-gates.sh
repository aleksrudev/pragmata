#!/usr/bin/env bash
# Pragmata DX Helper: Fail-Closed валидатор automated Hard Gates
# Работает на чистом bash (macOS / Linux) без внешних зависимостей.
#
# Использование:
#   .pragmata/scripts/pragmata-check-gates.sh --stage <stage-id> [опции]
#
# Опции:
#   --stage <id>        Обязательно: 01-discovery | 02-domain | 03-spec-design | 04-dev | 05-verify-ship
#   --slug <slug>       Slug фичи (обязателен для фаз 03..05)
#   --root <dir>        Корень проверяемого проекта/worktree (по умолчанию: .)
#   --has-frontend      Требовать наличие ui-spec.md в 03-spec-design
#   --check-human       Проверять, что в state.yaml для фазы выставлен human status: approved
#   --run-openspec      Запускать 'openspec validate', если CLI установлен
#   --check-clean-git   Проверять, что в git нет незакоммиченных правок и untracked-мусора

set -euo pipefail

STAGE=""
SLUG=""
ROOT="."
HAS_FRONTEND=false
CHECK_HUMAN=false
RUN_OPENSPEC=false
CHECK_CLEAN_GIT=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --stage) STAGE="$2"; shift 2 ;;
    --slug) SLUG="$2"; shift 2 ;;
    --root) ROOT="$2"; shift 2 ;;
    --has-frontend) HAS_FRONTEND=true; shift 1 ;;
    --check-human) CHECK_HUMAN=true; shift 1 ;;
    --run-openspec) RUN_OPENSPEC=true; shift 1 ;;
    --check-clean-git) CHECK_CLEAN_GIT=true; shift 1 ;;
    -h|--help)
      sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "Неизвестная опция: $1" >&2; exit 1 ;;
  esac
done

if [[ -z "$STAGE" ]]; then
  echo "Ошибка: укажи --stage <01-discovery|02-domain|03-spec-design|04-dev|05-verify-ship>" >&2
  exit 1
fi

case "$STAGE" in
  03-spec-design|04-dev|05-verify-ship)
    if [[ -z "$SLUG" ]]; then
      echo "Ошибка: для фазы '$STAGE' обязателен параметр --slug <feature-slug>" >&2
      exit 1
    fi
    STATE_FILE="${ROOT}/openspec/changes/${SLUG}/state.yaml"
    CHANGE_DIR="${ROOT}/openspec/changes/${SLUG}"
    ;;
  01-discovery|02-domain)
    STATE_FILE="${ROOT}/docs/project/state.yaml"
    CHANGE_DIR=""
    ;;
  *)
    echo "Ошибка: неизвестная фаза '$STAGE'" >&2
    exit 1
    ;;
esac

FAILURES=0
REPORT_ROWS=""

record_gate() {
  local id="$1"
  local kind="$2"
  local desc="$3"
  local status="$4"
  local evidence="$5"
  REPORT_ROWS="${REPORT_ROWS}| ${id} | ${kind} | ${desc} | **${status}** | ${evidence} |\n"
  if [[ "$status" == "FAIL" ]]; then
    FAILURES=$((FAILURES + 1))
  fi
}

check_artifacts() {
  local gate_id="$1"
  shift
  local missing=()
  local empty=()
  local placeholders=()
  local checked=()

  for rel in "$@"; do
    local full="${ROOT}/${rel}"
    if [[ ! -e "$full" ]]; then
      missing+=("$rel")
      continue
    fi
    if [[ -d "$full" ]]; then
      if [[ -z "$(find "$full" -type f -maxdepth 3 2>/dev/null)" ]]; then
        empty+=("$rel (пустая директория)")
      else
        checked+=("$rel")
      fi
      continue
    fi
    if [[ ! -s "$full" ]]; then
      empty+=("$rel")
      continue
    fi
    if grep -qE '(^|[^A-Za-z0-9_])(TBD|TODO)([^A-Za-z0-9_]|$)|<placeholder>' "$full"; then
      placeholders+=("$rel")
    else
      checked+=("$rel")
    fi
  done

  if [[ ${#missing[@]} -eq 0 && ${#empty[@]} -eq 0 && ${#placeholders[@]} -eq 0 ]]; then
    record_gate "$gate_id" "automated" "Обязательные артефакты существуют и без TBD/TODO" "PASS" "${checked[*]}"
  else
    local details=""
    [[ ${#missing[@]} -gt 0 ]] && details="${details}missing: ${missing[*]}; "
    [[ ${#empty[@]} -gt 0 ]] && details="${details}empty: ${empty[*]}; "
    [[ ${#placeholders[@]} -gt 0 ]] && details="${details}TBD/TODO: ${placeholders[*]}; "
    record_gate "$gate_id" "automated" "Обязательные артефакты существуют и без TBD/TODO" "FAIL" "${details}"
  fi
}

check_open_blockers() {
  local gate_id="$1"
  if [[ ! -f "$STATE_FILE" ]]; then
    record_gate "$gate_id" "automated" "state.yaml существует и open_blockers пуст" "FAIL" "не найден ${STATE_FILE}"
    return
  fi
  if grep -qE '^open_blockers:\s*\[\s*\]' "$STATE_FILE"; then
    record_gate "$gate_id" "automated" "state.yaml существует и open_blockers пуст" "PASS" "${STATE_FILE}: open_blockers: []"
  else
    record_gate "$gate_id" "automated" "state.yaml существует и open_blockers пуст" "FAIL" "в ${STATE_FILE} есть открытые блокеры"
  fi
}

check_openspec_cli() {
  local gate_id="$1"
  if [[ "$RUN_OPENSPEC" != "true" ]]; then
    return
  fi
  if ! command -v openspec >/dev/null 2>&1; then
    record_gate "$gate_id" "automated" "Валидация OpenSpec CLI" "FAIL" "CLI 'openspec' не установлен в PATH"
    return
  fi
  local cmd_out
  if [[ -n "$SLUG" ]]; then
    if cmd_out="$(cd "$ROOT" && openspec validate "$SLUG" --strict 2>&1)"; then
      record_gate "$gate_id" "automated" "Валидация OpenSpec CLI" "PASS" "openspec validate ${SLUG} --strict (exit 0)"
    else
      record_gate "$gate_id" "automated" "Валидация OpenSpec CLI" "FAIL" "$(echo "$cmd_out" | head -n 2 | tr '\n' ' ')"
    fi
  else
    if cmd_out="$(cd "$ROOT" && openspec validate --all 2>&1)"; then
      record_gate "$gate_id" "automated" "Валидация OpenSpec CLI" "PASS" "openspec validate --all (exit 0)"
    else
      record_gate "$gate_id" "automated" "Валидация OpenSpec CLI" "FAIL" "$(echo "$cmd_out" | head -n 2 | tr '\n' ' ')"
    fi
  fi
}

check_human_approved() {
  local gate_id="$1"
  if [[ "$CHECK_HUMAN" != "true" ]]; then
    return
  fi
  if [[ ! -f "$STATE_FILE" ]]; then
    record_gate "$gate_id" "human" "Human Gate подтверждён в state.yaml" "FAIL" "не найден ${STATE_FILE}"
    return
  fi
  # Ищем блок нужной фазы и проверяем status: "approved" внутри секции human
  if awk -v st="  ${STAGE}:" '
    $0 == st { in_stage=1; next }
    in_stage && /^  [0-9][0-9]-/ { in_stage=0 }
    in_stage && /human:/ { in_human=1; next }
    in_human && /status:[[:space:]]*"?approved"?/ { found=1; exit 0 }
    in_human && /^[[:space:]]{4}[a-z]/ { in_human=0 }
    END { exit(found ? 0 : 1) }
  ' "$STATE_FILE"; then
    record_gate "$gate_id" "human" "Human Gate подтверждён в state.yaml" "PASS" "${STAGE}: human.status = approved"
  else
    record_gate "$gate_id" "human" "Human Gate подтверждён в state.yaml" "FAIL" "${STAGE}: нет human.status: approved"
  fi
}

check_clean_git() {
  local gate_id="$1"
  if [[ "$CHECK_CLEAN_GIT" != "true" ]]; then
    return
  fi
  if ! git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    record_gate "$gate_id" "automated" "Дерево git чистое (нет untracked-мусора)" "FAIL" "${ROOT} не является git-репозиторием"
    return
  fi
  local dirty
  dirty="$(git -C "$ROOT" status --porcelain 2>/dev/null || true)"
  if [[ -z "$dirty" ]]; then
    record_gate "$gate_id" "automated" "Дерево git чистое (нет untracked-мусора)" "PASS" "git status --porcelain: clean"
  else
    local sample
    sample="$(echo "$dirty" | head -n 3 | tr '\n' '; ')"
    record_gate "$gate_id" "automated" "Дерево git чистое (нет untracked-мусора)" "FAIL" "незакоммиченные/untracked файлы: ${sample}"
  fi
}

# Проверки по фазам
case "$STAGE" in
  01-discovery)
    check_artifacts "G-01-A1" \
      "docs/project/discovery-qa.md" \
      "docs/project/discovery.md" \
      "docs/project/as-is-to-be.md" \
      "docs/project/business-processes.md"
    check_open_blockers "G-01-BLK"
    check_human_approved "G-01-H1"
    ;;

  02-domain)
    check_artifacts "G-02-A1" \
      "docs/project/event-storming.md" \
      "docs/project/glossary.md" \
      "docs/project/context-map.md" \
      "docs/project/roadmap.yaml" \
      "openspec/specs"
    check_openspec_cli "G-02-A2"
    check_open_blockers "G-02-BLK"
    check_human_approved "G-02-H1"
    ;;

  03-spec-design)
    REQ_03=(
      "openspec/changes/${SLUG}/proposal.md"
      "openspec/changes/${SLUG}/specs"
      "openspec/changes/${SLUG}/design.md"
      "openspec/changes/${SLUG}/test-plan.md"
      "openspec/changes/${SLUG}/tasks.md"
    )
    if [[ "$HAS_FRONTEND" == "true" ]]; then
      REQ_03+=("openspec/changes/${SLUG}/ui-spec.md")
    fi
    check_artifacts "G-03-A1" "${REQ_03[@]}"
    check_openspec_cli "G-03-A2"
    # Проверка наличия TC-01.. в test-plan.md
    if [[ -f "${CHANGE_DIR}/test-plan.md" ]] && grep -qE 'TC-[0-9]+' "${CHANGE_DIR}/test-plan.md"; then
      tc_count="$(grep -oE 'TC-[0-9]+' "${CHANGE_DIR}/test-plan.md" | sort -u | wc -l | xargs)"
      record_gate "G-03-A3" "automated" "test-plan.md содержит реестр тест-кейсов TC-*" "PASS" "найдено уникальных TC-*: ${tc_count}"
    else
      record_gate "G-03-A3" "automated" "test-plan.md содержит реестр тест-кейсов TC-*" "FAIL" "не найдены TC-* в test-plan.md"
    fi
    check_open_blockers "G-03-BLK"
    check_human_approved "G-03-H1"
    ;;

  04-dev)
    TASKS_FILE="${CHANGE_DIR}/tasks.md"
    if [[ -f "$TASKS_FILE" ]] && ! grep -qE '^\s*-\s*\[\s*\]' "$TASKS_FILE"; then
      record_gate "G-04-A1" "automated" "Все задачи в tasks.md отмечены выполненными" "PASS" "нет незакрытых '- [ ]' в tasks.md"
    else
      record_gate "G-04-A1" "automated" "Все задачи в tasks.md отмечены выполненными" "FAIL" "в tasks.md остались незакрытые '- [ ]' или файл отсутствует"
    fi
    check_open_blockers "G-04-BLK"
    ;;

  05-verify-ship)
    check_artifacts "G-05-A0" \
      "openspec/changes/${SLUG}/verification-report.md"
    VREPORT="${CHANGE_DIR}/verification-report.md"
    if [[ -f "$VREPORT" ]]; then
      TM_SECTION="$(awk '
        /^##[[:space:]]+2\.[[:space:]]+Traceability Matrix/ { in_tm=1; next }
        in_tm && /^##[[:space:]]+/ { in_tm=0 }
        in_tm { print }
      ' "$VREPORT")"
      if ! echo "$TM_SECTION" | grep -qE 'TC-[0-9]+'; then
        record_gate "G-05-A2" "automated" "Traceability Matrix в verification-report.md: строгий PASS для 100% TC-*" "FAIL" "в секции '## 2. Traceability Matrix' не найдены строки TC-*"
      else
        # Каждая строка с TC-* обязана заканчиваться строго ячейкой | PASS | или | `PASS` | без оговорок в скобках
        BAD_ROWS="$(echo "$TM_SECTION" | grep -E 'TC-[0-9]+' | grep -vE '\|\s*`?PASS`?\s*\|\s*$' || true)"
        if [[ -z "$BAD_ROWS" ]]; then
          tc_pass_count="$(echo "$TM_SECTION" | grep -oE 'TC-[0-9]+' | sort -u | wc -l | xargs)"
          record_gate "G-05-A2" "automated" "Traceability Matrix в verification-report.md: строгий PASS для 100% TC-*" "PASS" "${tc_pass_count} TC-* в Traceability Matrix, все строго PASS (без оговорок)"
        else
          bad_tcs="$(echo "$BAD_ROWS" | grep -oE 'TC-[0-9]+' | tr '\n' ' ' | xargs)"
          record_gate "G-05-A2" "automated" "Traceability Matrix в verification-report.md: строгий PASS для 100% TC-*" "FAIL" "нестрогий/неуспешный статус (запрещён 'бумажный PASS' с оговорками): ${bad_tcs}"
        fi
      fi
    else
      record_gate "G-05-A2" "automated" "Traceability Matrix в verification-report.md: строгий PASS для 100% TC-*" "FAIL" "не найден ${VREPORT}"
    fi
    check_openspec_cli "G-05-A3"
    check_clean_git "G-05-A4"
    check_open_blockers "G-05-BLK"
    check_human_approved "G-05-H1"
    ;;
esac

echo "### Gate Report — Фаза \`${STAGE}\`"
echo ""
echo "| Gate ID | Тип | Проверка | Статус | Доказательство |"
echo "| --- | --- | --- | --- | --- |"
printf "%b" "$REPORT_ROWS"
echo ""

if [[ $FAILURES -gt 0 ]]; then
  echo "RESULT: BLOCKED (${FAILURES} failed gate(s)) — переход на следующую фазу ЗАПРЕЩЁН."
  exit 1
fi

echo "RESULT: PASS — все проверенные гейты пройдены."
exit 0
