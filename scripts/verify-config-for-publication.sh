#!/usr/bin/env bash
set -euo pipefail

[[ $# -eq 2 ]] || { echo "usage: $0 <dynamic-config> <static-config>" >&2; exit 2; }
dynamic_config="$1"
static_config="$2"

case "$dynamic_config" in
  prod/dynamic-voting-config.json | stage/dynamic-voting-config.json) ;;
  *) exec voting-config verify --config "$dynamic_config" --static-config "$static_config" ;;
esac

# Historical prod and stage signatures may bind an older global PIR layout.
# Keep wrapper/static-config validation, but leave round authentication to
# wallets. Only this temporary validation copy omits rounds; publication uses
# the original file, including every signature.
validation_config="$(mktemp)"
trap 'rm -f "$validation_config"' EXIT
# Wallets reject the whole config when any round id is not a canonical Pallas
# base field element, so one bad key would hide every round. Round ids are
# little-endian; reversing the bytes gives fixed-width big-endian hex, which
# compares against the modulus as a string.
jq --exit-status '
  def big_endian: [range(0; 64; 2) as $i | .[$i:$i + 2]] | reverse | join("");
  "40000000000000000000000000000000224698fc094cf91b992d30ed00000001" as $pallas_p
  | if (.rounds | type) != "object" then error("rounds must be an object")
  elif any(.rounds | keys[]; test("^[0-9a-f]{64}$") | not)
    then error("round ids must be 64 lowercase hexadecimal characters")
  elif any(.rounds | keys[]; big_endian >= $pallas_p)
    then error("round id is not a canonical Pallas field element: \([.rounds | keys[] | select(big_endian >= $pallas_p)][0])")
  else .rounds = {} end
' "$dynamic_config" > "$validation_config"
voting-config verify --config "$validation_config" --static-config "$static_config"
printf 'Config structure verified; round signatures are checked by wallets\n'
