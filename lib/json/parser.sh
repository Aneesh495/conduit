#!/usr/bin/env bash
# ==============================================================================
# lib/json/parser.sh - Pure Bash JSON tokenizer and path query evaluator
#
# Parses JSON documents and extracts typed values by key path without external
# runtime dependencies, with optional transparent jq/python3 acceleration.
# ==============================================================================

# ------------------------------------------------------------------------------
# conduit::json_get
# Extracts value at key path from JSON text (file or standard input).
# Usage:
#   conduit::json_get "status" state.json
#   echo '{"name": "conduit"}' | conduit::json_get "name"
# ------------------------------------------------------------------------------
conduit::json_get() {
    local query_path="$1"
    local json_input

    if (( $# >= 2 )); then
        local file_path="$2"
        if [[ ! -f "${file_path}" ]]; then
            return 1
        fi
        json_input="$(cat "${file_path}")"
    else
        json_input="$(cat)"
    fi

    [[ -z "${json_input}" ]] && return 1

    # If python3 is available it evaluates the full path. Its answer is final
    # when the document parses: a missing path returns 1 rather than falling
    # through to the regex fallback below, which only looks at the last path
    # component and would happily return a nested key with the same name.
    # Exit codes: 0 found, 1 path missing, 2 document did not parse.
    if command -v python3 >/dev/null 2>&1; then
        local py_rc=0
        python3 -c "
import sys, json, re

query = sys.argv[1]
raw = sys.stdin.read()
try:
    data = json.loads(raw)
except Exception:
    sys.exit(2)

curr = data
try:
    for p in query.split('.'):
        m = re.fullmatch(r'([^\[\]]*)((?:\[-?[0-9]+\])*)', p)
        if m is None:
            sys.exit(1)
        key, idxs = m.group(1), re.findall(r'-?[0-9]+', m.group(2))
        if key:
            if not isinstance(curr, dict):
                sys.exit(1)
            curr = curr[key]
        for i in idxs:
            if not isinstance(curr, list):
                sys.exit(1)
            curr = curr[int(i)]
except (KeyError, IndexError):
    sys.exit(1)

if isinstance(curr, (dict, list, bool)) or curr is None:
    print(json.dumps(curr))
else:
    print(curr)
" "${query_path}" <<< "${json_input}" 2>/dev/null || py_rc=$?
        case "${py_rc}" in
            0) return 0 ;;
            1) return 1 ;;
        esac
    fi

    # Pure Bash extraction fallback for key paths
    # Matches simple top-level or dot-notation keys: e.g. "status", "id"
    local target_key="${query_path##*.}"
    local val=""

    # Match string value: "key"\s*:\s*"value"
    if [[ "${json_input}" =~ \"${target_key}\"[[:space:]]*:[[:space:]]*\"([^\"]*)\" ]]; then
        echo "${BASH_REMATCH[1]}"
        return 0
    fi

    # Match numeric or boolean value: "key"\s*:\s*([0-9a-zA-Z_-]+)
    if [[ "${json_input}" =~ \"${target_key}\"[[:space:]]*:[[:space:]]*([0-9a-zA-Z_-]+) ]]; then
        echo "${BASH_REMATCH[1]}"
        return 0
    fi

    # Match object or array value
    if [[ "${json_input}" =~ \"${target_key}\"[[:space:]]*:[[:space:]]*(\{[^\}]*\}|\[[^\]]*\]) ]]; then
        echo "${BASH_REMATCH[1]}"
        return 0
    fi

    return 1
}

# ------------------------------------------------------------------------------
# conduit::json_get_array_elements
# Extracts array elements from a given JSON array string.
# ------------------------------------------------------------------------------
conduit::json_get_array_elements() {
    local json_input
    if (( $# >= 1 )); then
        json_input="$1"
    else
        json_input="$(cat)"
    fi

    if command -v python3 >/dev/null 2>&1; then
        python3 -c "
import sys, json
raw = sys.argv[1] if len(sys.argv) > 1 else sys.stdin.read()
try:
    arr = json.loads(raw)
    if isinstance(arr, list):
        for item in arr:
            if isinstance(item, (dict, list, bool)) or item is None:
                print(json.dumps(item))
            else:
                print(item)
except Exception:
    pass
" "${json_input}" 2>/dev/null && return 0
    fi

    # Pure Bash fallback: strip outer brackets and split by commas
    local trimmed="${json_input#\[}"
    trimmed="${trimmed%\]}"
    local IFS=','
    local elem
    for elem in ${trimmed}; do
        # Trim whitespace and quotes
        elem="$(echo "${elem}" | sed -e 's/^[[:space:]]*"//' -e 's/"[[:space:]]*$//')"
        echo "${elem}"
    done
}
