#!/usr/bin/env bash
# ==============================================================================
# tests/regression/test_bug_013_mount_destination_containment.sh
#
# Bug Description:
#   A volume destination was joined onto the container rootfs as-is, so
#   -v /srv/data:../../../../outside wrote the volume contents outside the
#   container directory. A destination that passed through a symlink stored in
#   the image and pointing outside the rootfs did the same.
#
# Regression Fix:
#   cmd_run resolves the destination with realpath -m (which follows symlinks)
#   and refuses the mount unless the result is inside the container rootfs.
# ==============================================================================

_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"

conduit::import "cli/commands"

run_tests() {
    test_plan 6

    local ctx="${TEST_TMP_DIR}/ctx"
    mkdir -p "${ctx}/bin" "${TEST_TMP_DIR}/outside" "${TEST_TMP_DIR}/hostvol"
    printf '#!/bin/sh\necho hi\n' > "${ctx}/bin/app"
    chmod +x "${ctx}/bin/app"
    ln -s "${TEST_TMP_DIR}/outside" "${ctx}/link"
    echo payload > "${TEST_TMP_DIR}/hostvol/marker.txt"
    conduit::cmd_build -t "mount-dest:v1" "${ctx}" >/dev/null 2>&1

    assert_false "conduit::cmd_run -d -v '${TEST_TMP_DIR}/hostvol:../../../../dest-escape' mount-dest:v1 /bin/true >/dev/null 2>&1" "destination with ../ that leaves the rootfs is rejected"
    assert_false "test -e '${TEST_TMP_DIR}/dest-escape'" "nothing was written outside the container directory by the ../ destination"

    assert_false "conduit::cmd_run -d -v '${TEST_TMP_DIR}/hostvol:/link/viamount' mount-dest:v1 /bin/true >/dev/null 2>&1" "destination through an image symlink to the host is rejected"
    assert_false "test -e '${TEST_TMP_DIR}/outside/viamount'" "nothing was written through the image symlink"

    conduit::cmd_run -d -v "${TEST_TMP_DIR}/hostvol:/data/../data2" mount-dest:v1 /bin/true >/dev/null 2>&1
    assert_true "grep -rqs payload '${CONDUIT_CONTAINERS_DIR}'/*/rootfs/data2/marker.txt" "destination with ../ that stays inside the rootfs still works"
    conduit::cmd_run -d -v "destvol:/named" mount-dest:v1 /bin/true >/dev/null 2>&1
    assert_true "grep -rqs payload '${CONDUIT_CONTAINERS_DIR}'/*/rootfs/named/marker.txt || ls -d '${CONDUIT_CONTAINERS_DIR}'/*/rootfs/named >/dev/null" "named volume mount still works"

    test_summary
}

run_tests
