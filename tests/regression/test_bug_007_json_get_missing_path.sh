#!/usr/bin/env bash
# ==============================================================================
# tests/regression/test_bug_007_json_get_missing_path.sh
#
# Bug Description:
#   When python3 could not resolve a key path, json_get fell back to a regex
#   on the last path component and returned any nested key with that name,
#   so json_require_keys accepted documents missing a required top-level key.
#   null values were printed as Python's "None".
#
# Regression Fix:
#   The python3 evaluator is authoritative for documents that parse; missing
#   paths return 1 and null/true/false are printed in JSON form.
# ==============================================================================

_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"

conduit::import "json/parser"
conduit::import "json/validator"

run_tests() {
    test_plan 8

    local doc='{"meta": {"name": "web", "status": "running"}, "ports": [[80, 8080], [443]], "v": null, "on": true}'

    assert_false "conduit::json_get 'name' <<< '${doc}'" "top-level lookup does not return a nested key"
    assert_false "conduit::json_get 'spec.status' <<< '${doc}'" "missing parent path is reported as missing"
    assert_false "conduit::json_require_keys '${doc}' 'name'" "json_require_keys rejects a key that only exists nested"
    assert_eq "$(conduit::json_get 'meta.name' <<< "${doc}")" "web" "nested path still resolves"
    assert_eq "$(conduit::json_get 'ports[0][1]' <<< "${doc}")" "8080" "chained array indexes resolve"
    assert_eq "$(conduit::json_get 'v' <<< "${doc}")" "null" "null is printed as JSON null"
    assert_eq "$(conduit::json_get 'on' <<< "${doc}")" "true" "booleans are printed as JSON booleans"
    assert_eq "$(conduit::json_get_array_elements '[1, null, false]' | tr '\n' ' ')" "1 null false " "array elements use JSON literals"

    test_summary
}

run_tests
