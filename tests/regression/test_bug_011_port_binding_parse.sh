#!/usr/bin/env bash
# ==============================================================================
# tests/regression/test_bug_011_port_binding_parse.sh
#
# Bug Description:
#   parse_port_binding accepted "08:80" (bash read 08 as invalid octal, the range
#   check errored and the function still returned 0), accepted 20-digit ports
#   that wrap around in bash arithmetic, and passed any protocol through.
#
# Regression Fix:
#   Ports are limited to five digits and evaluated in base 10, and the protocol
#   must be tcp or udp (case-insensitive).
# ==============================================================================

_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"

conduit::import "core/types"

run_tests() {
    test_plan 9

    assert_eq "$(conduit::parse_port_binding "08:080" 2>&1)" "0.0.0.0 8 80 tcp" "leading zeros are decimal, not octal"
    assert_false "conduit::parse_port_binding 8080:09999999 2>/dev/null" "zero-padded oversized port is rejected"
    assert_false "conduit::parse_port_binding 18446744073709551696:80 2>/dev/null" "port that wraps 64-bit arithmetic is rejected"
    assert_false "conduit::parse_port_binding 65536:80 2>/dev/null" "port above 65535 is rejected"
    assert_false "conduit::parse_port_binding 8080:80/sctpx 2>/dev/null" "unknown protocol is rejected"
    assert_eq "$(conduit::parse_port_binding "8080:80/UDP")" "0.0.0.0 8080 80 udp" "protocol is normalised to lowercase"
    assert_eq "$(conduit::parse_port_binding "127.0.0.1:8080:80")" "127.0.0.1 8080 80 tcp" "host ip form unchanged"
    assert_eq "$(conduit::parse_port_binding "80")" "0.0.0.0 0 80 tcp" "bare container port still requests an ephemeral host port"
    assert_eq "$(conduit::parse_port_binding "65535:1/tcp")" "0.0.0.0 65535 1 tcp" "range boundaries accepted"

    test_summary
}

run_tests
