#!/usr/bin/env bash
# template-in-store.sh ARCH/NAME: print each version of the template that the
# local store has, as ARCH/NAME@VERSION, or nothing when it has none. A version
# whose default variant is not built does not count, because a lab refuses it.
# When vmlab cannot list the store, the script fails, so that no build starts.
set -euo pipefail

ref=${1:?usage: template-in-store.sh ARCH/NAME}
command -v jq >/dev/null || { echo "jq is required" >&2; exit 1; }
store=$(vmlab template list --json)
jq -r --arg ref "$ref" '
  .[]
  | select("\(.arch)/\(.name)" == $ref)
  | select((.variants_expected != true) or any(.variants[]?; .default))
  | "\($ref)@\(.version)"' <<<"$store"
