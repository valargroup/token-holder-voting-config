#!/usr/bin/env bash
# Checks that publication rejects a round id that wallets would reject.
set -euo pipefail

fail() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/../.." && pwd)"
# shellcheck disable=SC1091
source "${script_dir}/lib/test-helpers.sh"
test_root="$(make_test_temp_dir round-id-canonical-test)"
trap 'rm -rf "$test_root"' EXIT

# Little-endian value above the Pallas modulus. It reached the stage config on
# 2026-11-26 and stopped wallets from loading any stage round.
bad_id="4ead7e7a39a996e24101ed71bb16654cab987c17470bcfc5c50ec04eead08b91"
# The publication rule is chosen by this relative path.
mkdir -p "${test_root}/stage"
config="stage/dynamic-voting-config.json"
jq --arg id "$bad_id" '.rounds[$id] = (.rounds | to_entries[0].value)' \
  "${repo_root}/stage/dynamic-voting-config.json" > "${test_root}/${config}"

set +e
output="$(cd "$test_root" && "${repo_root}/scripts/verify-config-for-publication.sh" \
  "$config" "${repo_root}/stage/static-voting-config.json" 2>&1)"
status=$?
set -e

[[ "$status" -ne 0 ]] || fail "publication accepted non-canonical round id"
grep -F "round id is not a canonical Pallas field element: ${bad_id}" \
  <<< "$output" >/dev/null || fail "rejected for an unexpected reason: ${output}"
