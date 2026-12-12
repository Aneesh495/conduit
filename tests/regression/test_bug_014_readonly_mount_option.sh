#!/usr/bin/env bash
# ==============================================================================
# tests/regression/test_bug_014_readonly_mount_option.sh
#
# Bug Description:
#   parse_mount_spec reported the ":ro" option, but cmd_run never used it and
#   hardlinked the source into the rootfs. Writing to a file under a ":ro"
#   mount changed the host file, and the host file's permissions were shared.
#
# Regression Fix:
#   A read-only mount copies the source without hardlinks and removes write
#   permission from the copy, so the host files are neither shared nor changed.
#   Read-write mounts keep the hardlink behaviour.
# ==============================================================================

_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"

conduit::import "cli/commands"

run_tests() {
    test_plan 6

    local ctx="${TEST_TMP_DIR}/ctx"
    mkdir -p "${ctx}/bin" "${TEST_TMP_DIR}/hostvol/sub"
    printf '#!/bin/sh\necho hi\n' > "${ctx}/bin/app"
    chmod +x "${ctx}/bin/app"
    echo payload > "${TEST_TMP_DIR}/hostvol/marker.txt"
    echo sub > "${TEST_TMP_DIR}/hostvol/sub/s.txt"
    conduit::cmd_build -t "mount-ro:v1" "${ctx}" >/dev/null 2>&1

    conduit::cmd_run -d -v "${TEST_TMP_DIR}/hostvol:/rodata:ro" mount-ro:v1 /bin/true >/dev/null 2>&1
    local ro_copy
    ro_copy="$(ls -d "${CONDUIT_CONTAINERS_DIR}"/*/rootfs/rodata 2>/dev/null | head -1)"
    assert_true "grep -qs payload '${ro_copy}/marker.txt'" "read-only mount still copies the source contents"
    local links
    links="$(stat -c %h "${TEST_TMP_DIR}/hostvol/marker.txt" 2>/dev/null || stat -f %l "${TEST_TMP_DIR}/hostvol/marker.txt")"
    assert_eq "${links}" "1" "read-only mount does not hardlink the host file"
    assert_false "bash -c 'echo changed > \"${ro_copy}/marker.txt\"' 2>/dev/null" "file under a read-only mount is not writable"
    assert_false "touch '${ro_copy}/sub/new.txt' 2>/dev/null" "directory under a read-only mount does not accept new files"
    assert_eq "$(cat "${TEST_TMP_DIR}/hostvol/marker.txt")" "payload" "host file is unchanged"
    assert_true "test -w '${TEST_TMP_DIR}/hostvol/marker.txt'" "host file keeps its write permission"

    test_summary
}

run_tests
