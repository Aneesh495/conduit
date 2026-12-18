#!/usr/bin/env bash
# ==============================================================================
# tests/unit/test_dag.sh - DAG topological sorting and cycle detection tests
# ==============================================================================

_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"

conduit::import "orchestrator/dag"

dag_without_python() (
    command() {
        if [[ "$1" == "-v" && "$2" == "python3" ]]; then
            return 1
        fi
        builtin command "$@"
    }
    conduit::dag_toposort "$1"
)

run_tests() {
    test_plan 8

    # Linear dependency graph: frontend depends on backend, backend depends on db
    local linear_graph="frontend:backend backend:db db:"
    local sorted
    sorted="$(conduit::dag_toposort "${linear_graph}")"
    assert_eq "${sorted}" "db backend frontend" "dag_toposort resolves linear dependency chain"

    # Diamond dependency graph: d depends on b and c; b and c depend on a
    local diamond_graph="d:b,c b:a c:a a:"
    local diamond_sorted
    diamond_sorted="$(conduit::dag_toposort "${diamond_graph}")"
    assert_contains "${diamond_sorted}" "a" "diamond sort contains root node a"
    # Root a must precede b, c, and d
    local -a nodes=(${diamond_sorted})
    assert_eq "${nodes[0]}" "a" "root dependency 'a' is scheduled strictly first"

    # Cyclic dependency detection: a depends on b, b depends on a
    local cyclic_graph="a:b b:a"
    assert_false "conduit::dag_toposort '${cyclic_graph}'" "dag_toposort detects two-node cycle and returns error"

    local fallback_sorted fallback_status=0
    fallback_sorted="$(dag_without_python "front:api api:db db:")" || fallback_status=$?
    assert_eq "${fallback_status}:${fallback_sorted}" "0:db api front" "Bash fallback returns a space-separated chain"

    fallback_status=0
    fallback_sorted="$(dag_without_python "left:root right:root root:" 2>/dev/null)" || fallback_status=$?
    if [[ "${fallback_status}" == 0 && ( "${fallback_sorted}" == "root left right" || "${fallback_sorted}" == "root right left" ) ]]; then
        test_ok "Bash fallback visits both successors of a shared dependency"
    else
        test_fail "Bash fallback visits both successors of a shared dependency" "exit ${fallback_status}, order '${fallback_sorted}'"
    fi

    local ties="front:api other: auxiliary: api:"
    local order_one order_two
    order_one="$(PYTHONHASHSEED=1 conduit::dag_toposort "${ties}")"
    order_two="$(PYTHONHASHSEED=2 conduit::dag_toposort "${ties}")"
    assert_eq "${order_one}|${order_two}" "api other auxiliary front|api other auxiliary front" "DAG tie breaks are stable across Python hash seeds"
    assert_eq "$(dag_without_python "${ties}")" "api other auxiliary front" "Bash fallback uses the same first-seen order for DAG ties"

    test_summary
}

run_tests
