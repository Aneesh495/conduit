#!/usr/bin/env bash
# ==============================================================================
# tests/regression/test_bug_015_port_host_ip_validation.sh
#
# Bug Description:
#   The host IP in "-p HOST_IP:HOST_PORT:CONTAINER_PORT" was never checked, and
#   cmd_run read parse_port_binding through a process substitution that dropped
#   its exit status. "-p abc:18080:80" let run exit 0 while the proxy failed to
#   bind in the background and nothing listened on the port.
#
# Regression Fix:
#   parse_port_binding requires the host IP to be a dotted-quad IPv4 address
#   with octets 0-255, and cmd_run stops when the parser rejects a spec.
# ==============================================================================

_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"

conduit::import "core/types"
conduit::import "cli/commands"

run_tests() {
    test_plan 8

    assert_false "conduit::parse_port_binding 'abc:8080:80' 2>/dev/null" "non-numeric host IP is rejected"
    assert_false "conduit::parse_port_binding '999.1.1.1:8080:80' 2>/dev/null" "host IP octet above 255 is rejected"
    assert_false "conduit::parse_port_binding ':8080:80' 2>/dev/null" "empty host IP is rejected"
    assert_false "conduit::parse_port_binding '1.2.3:8080:80' 2>/dev/null" "host IP with three octets is rejected"
    assert_eq "$(conduit::parse_port_binding "127.0.0.1:8080:80")" "127.0.0.1 8080 80 tcp" "valid host IP form unchanged"
    assert_eq "$(conduit::parse_port_binding "8080:80")" "0.0.0.0 8080 80 tcp" "two-part form still defaults to 0.0.0.0"

    local ctx="${TEST_TMP_DIR}/ctx"
    mkdir -p "${ctx}/bin"
    printf '#!/bin/sh\necho hi\n' > "${ctx}/bin/app"
    chmod +x "${ctx}/bin/app"
    conduit::cmd_build -t "host-ip:v1" "${ctx}" >/dev/null 2>&1
    assert_false "conduit::cmd_run -d -p 'abc:18081:80' host-ip:v1 /bin/true >/dev/null 2>&1" "run with an invalid host IP fails"
    assert_false "conduit::cmd_run -d -p 'notaport' host-ip:v1 /bin/true >/dev/null 2>&1" "run with an invalid port spec fails"

    test_summary
}

run_tests
