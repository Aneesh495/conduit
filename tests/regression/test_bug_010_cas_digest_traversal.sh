#!/usr/bin/env bash
# ==============================================================================
# tests/regression/test_bug_010_cas_digest_traversal.sh
#
# Bug Description:
#   cas_path/cas_has/cas_get joined any string onto the blob directory, so a
#   digest such as "../../../etc/hostname" (for example a layer digest in an
#   image manifest) read files outside the CAS store.
#
# Regression Fix:
#   Digests must be 64 lowercase hex characters (optionally "sha256:"-prefixed).
# ==============================================================================

_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"

conduit::import "storage/cas"

run_tests() {
    test_plan 8

    conduit::cas_init
    local outside="${CONDUIT_BLOB_DIR}/secret.txt"
    echo "outside the store" > "${outside}"

    local digest
    digest="$(echo "blob content" | conduit::cas_put_stream)"

    assert_false "conduit::cas_get ../secret.txt >/dev/null" "cas_get rejects a relative traversal digest"
    assert_false "conduit::cas_has ../secret.txt" "cas_has rejects a relative traversal digest"
    assert_false "conduit::cas_get 'sha256:../secret.txt' >/dev/null" "prefixed traversal digest is rejected"
    assert_false "conduit::cas_path '${outside}' >/dev/null" "absolute path is not a digest"
    assert_false "conduit::cas_path '${digest:0:63}' >/dev/null" "truncated digest is rejected"

    assert_true "conduit::cas_has '${digest}'" "stored blob is found by its digest"
    assert_eq "$(conduit::cas_get "sha256:${digest}")" "blob content" "sha256: prefix still accepted"
    assert_eq "$(conduit::cas_path "${digest}")" "${CONDUIT_BLOB_DIR}/sha256/${digest}" "valid digest maps into the store"

    test_summary
}

run_tests
