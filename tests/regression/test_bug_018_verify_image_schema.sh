#!/usr/bin/env bash
# The same manifest checks must run when Python optimizations are enabled.
_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"
root="$(cd "${_TEST_DIR}/../.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/images"
test_plan 4
for opt in "" "-O"; do
    printf '%s\n' '{"schemaVersion":1,"layers":[]}' >"$scratch/images/sample.json"
    CONDUIT_STATE_DIR="$scratch" python3 $opt "$root/tools/verify_evidence.py" >"$scratch/out" 2>&1
    assert_eq "$?" "1" "reject invalid OCI schema version (python $opt)"
    printf '%s\n' '{"schemaVersion":2,"layers":[]}' >"$scratch/images/sample.json"
    CONDUIT_STATE_DIR="$scratch" python3 $opt "$root/tools/verify_evidence.py" >"$scratch/out" 2>&1
    assert_eq "$?" "0" "accept correct OCI schema version (python $opt)"
done
test_summary
