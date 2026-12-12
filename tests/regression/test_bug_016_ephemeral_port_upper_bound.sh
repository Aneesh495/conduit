#!/usr/bin/env bash
# ==============================================================================
# tests/regression/test_bug_016_ephemeral_port_upper_bound.sh
#
# Bug Description:
#   Ephemeral host ports were chosen as 49152 + (RANDOM % 16383). The range
#   49152-65535 holds 16384 ports, so 65535 could never be allocated.
#
# Regression Fix:
#   The offset uses RANDOM % 16384, which covers the whole range.
# ==============================================================================

_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"

conduit::import "net/port_alloc"

run_tests() {
    test_plan 3

    # Treat every port as free so the first candidate is returned.
    conduit::port_is_in_use() { return 1; }

    local mn=99999 mx=0 c i
    for (( i = 0; i < 200000; i++ )); do
        c="$(conduit::port_allocate_ephemeral)"
        (( c < mn )) && mn=$c
        (( c > mx )) && mx=$c
    done
    assert_eq "${mn}" "49152" "lowest ephemeral candidate is 49152"
    assert_eq "${mx}" "65535" "highest ephemeral candidate is 65535"
    assert_true "(( mx <= 65535 && mn >= 49152 ))" "candidates stay inside the ephemeral range"

    test_summary
}

run_tests
