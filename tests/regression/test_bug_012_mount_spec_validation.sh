#!/usr/bin/env bash
# ==============================================================================
# tests/regression/test_bug_012_mount_spec_validation.sh
#
# Bug Description:
#   'conduit run' read the result of parse_mount_spec through a process
#   substitution, so a rejected spec was ignored and left the source empty.
#   'cp -al /. ...' then 'cp -a /.' copied the whole host root into the
#   container rootfs. Specs with an empty source or destination (":/data",
#   "/srv/data:") did the same, and a bind source that did not exist was
#   skipped silently while the container still started.
#
# Regression Fix:
#   parse_mount_spec rejects empty sources and destinations and bind sources
#   that are not existing directories, and cmd_run calls it directly so a
#   rejected spec stops the run with a nonzero status.
# ==============================================================================

_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"

conduit::import "storage/volume"
conduit::import "cli/commands"

run_tests() {
    test_plan 8

    assert_false "conduit::parse_mount_spec ':/data' 2>/dev/null" "empty source is rejected"
    assert_false "conduit::parse_mount_spec '/srv/data:' 2>/dev/null" "empty destination is rejected"
    assert_false "conduit::parse_mount_spec 'noseparator' 2>/dev/null" "spec without a separator is rejected"
    assert_false "conduit::parse_mount_spec '${TEST_TMP_DIR}/missing:/data' 2>/dev/null" "missing bind source is rejected"
    echo x > "${TEST_TMP_DIR}/file"
    assert_false "conduit::parse_mount_spec '${TEST_TMP_DIR}/file:/data' 2>/dev/null" "bind source that is a file is rejected"

    mkdir -p "${TEST_TMP_DIR}/hostvol"
    echo payload > "${TEST_TMP_DIR}/hostvol/marker.txt"
    assert_eq "$(conduit::parse_mount_spec "${TEST_TMP_DIR}/hostvol:/data:ro")" "${TEST_TMP_DIR}/hostvol /data true" "valid bind spec still parses"

    local ctx="${TEST_TMP_DIR}/ctx"
    mkdir -p "${ctx}/bin"
    printf '#!/bin/sh\necho hi\n' > "${ctx}/bin/app"
    chmod +x "${ctx}/bin/app"
    conduit::cmd_build -t "mount-spec:v1" "${ctx}" >/dev/null 2>&1

    assert_false "conduit::cmd_run -d -v ':/data' mount-spec:v1 /bin/true >/dev/null 2>&1" "run with an empty mount source fails"
    conduit::cmd_run -d -v "${TEST_TMP_DIR}/hostvol:/data" mount-spec:v1 /bin/true >/dev/null 2>&1
    assert_true "grep -rqs payload '${CONDUIT_CONTAINERS_DIR}'/*/rootfs/data/marker.txt" "valid bind mount still copies the source into the rootfs"

    test_summary
}

run_tests
