#!/usr/bin/env bash
# ==============================================================================
# tests/regression/test_bug_009_ipam_static_ip_validation.sh
#
# Bug Description:
#   ipam_allocate leased any requested static address without validation: the
#   gateway, the network/broadcast addresses, out-of-subnet hosts and even
#   non-addresses such as "banana" were all accepted.
#
# Regression Fix:
#   Static requests must be a host address inside 10.88.0.0/16 that is not the
#   network, gateway or broadcast address, and collisions use exact matching.
# ==============================================================================

_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"

conduit::import "net/ipam"

run_tests() {
    test_plan 10

    local net="static_net"
    conduit::ipam_init "${net}"

    assert_false "conduit::ipam_allocate ${net} c1 10.88.0.1" "gateway address is rejected"
    assert_false "conduit::ipam_allocate ${net} c1 10.88.0.0" "network address is rejected"
    assert_false "conduit::ipam_allocate ${net} c1 10.88.255.255" "broadcast address is rejected"
    assert_false "conduit::ipam_allocate ${net} c1 192.168.1.10" "address outside the subnet is rejected"
    assert_false "conduit::ipam_allocate ${net} c1 10.88.1.256" "octet above 255 is rejected"
    assert_false "conduit::ipam_allocate ${net} c1 banana" "non-address is rejected"

    local got
    got="$(conduit::ipam_allocate "${net}" c2 10.88.3.7)"
    assert_eq "${got}" "10.88.3.7" "valid static address is leased"
    assert_false "conduit::ipam_allocate ${net} c3 10.88.003.007" "zero-padded form of a leased address collides"
    assert_true "conduit::ipam_allocate ${net} c4 10.88.3.70" "address sharing a prefix with a lease is still available"

    local leases="${CONDUIT_NETWORKS_DIR}/${net}/leases.txt"
    assert_eq "$(wc -l < "${leases}" | tr -d ' ')" "2" "only the two valid requests were recorded"

    test_summary
}

run_tests
