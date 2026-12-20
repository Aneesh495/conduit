#!/usr/bin/env bash
# verify_evidence.py --help used to run the audit instead of printing usage.

_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"

run_tests() {
    test_plan 4

    local root
    root="$(cd "${_TEST_DIR}/../.." && pwd)"
    local out err status

    out="$(python3 "${root}/tools/verify_evidence.py" --help 2>/tmp/verify-evidence-help.err)"
    status=$?
    err="$(cat /tmp/verify-evidence-help.err)"
    assert_eq "${status}" "0" "--help exits 0"
    assert_contains "${out}" "Usage: python3 tools/verify_evidence.py" "--help prints usage"
    if [[ "${out}" == *"Auditing Conduit state root"* ]]; then
        assert_eq "audit" "usage" "--help does not run the audit"
    else
        assert_eq "usage" "usage" "--help does not run the audit"
    fi

    python3 "${root}/tools/verify_evidence.py" unexpected >/tmp/verify-evidence-unexpected.out 2>/tmp/verify-evidence-unexpected.err
    status=$?
    assert_eq "${status}" "2" "unexpected argument exits 2"

    test_summary
}

run_tests
