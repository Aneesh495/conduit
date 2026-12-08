#!/usr/bin/env bash
# ==============================================================================
# tests/regression/test_bug_008_json_escape_control_chars.sh
#
# Bug Description:
#   json_escape only handled \n, \r and \t. Any other control byte (ESC from
#   coloured output, \b, \f, 0x01...) was copied raw into JSON strings, which
#   RFC 8259 forbids, so state and provenance documents failed to parse.
#
# Regression Fix:
#   Remaining U+0001..U+001F bytes are written as \b, \f or \u00XX.
# ==============================================================================

_TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_TEST_DIR}/../test_helper.sh"

conduit::import "json/serializer"
conduit::import "json/validator"

run_tests() {
    test_plan 5

    local raw=$'esc\x1b[31mred\x1b[0m bell\x07 bs\b ff\f soh\x01 us\x1f tab\t nl\n end'
    local escaped
    escaped="$(conduit::json_escape "${raw}")"

    assert_eq "${escaped}" 'esc\u001b[31mred\u001b[0m bell\u0007 bs\b ff\f soh\u0001 us\u001f tab\t nl\n end' "control bytes use JSON escapes"

    local decoded
    decoded="$(printf '"%s"' "${escaped}" | python3 -c 'import json, sys; sys.stdout.write(json.loads(sys.stdin.read()))')"
    assert_eq "${decoded}" "${raw}" "escaped string decodes back to the original bytes"

    conduit::json_builder_init
    conduit::json_field_str "log" "${raw}"
    local doc
    doc="$(conduit::json_builder_render)"
    assert_true "printf '%s' '${doc//\'/}' | python3 -c 'import json, sys; json.load(sys.stdin)'" "builder output with control bytes is valid JSON"

    assert_eq "$(conduit::json_escape 'plain "text" \ path')" 'plain \"text\" \\ path' "quotes and backslashes unchanged"
    assert_eq "$(conduit::json_escape $'caf\xc3\xa9')" $'caf\xc3\xa9' "UTF-8 bytes are left alone"

    test_summary
}

run_tests
