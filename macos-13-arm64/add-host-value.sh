#!/usr/bin/env bash
# add-host-value.sh FILE: put the field pmp_clpc_name in FILE, which vmlab's
# script macos-image-keys.pl wrote on the Mac, into the host configuration of
# vmlab (~/.config/vmlab/config.wcl). It asks nothing and prints no value. A
# second run with the same file changes nothing.
set -euo pipefail
umask 077

from=${1:?usage: add-host-value.sh FILE}
config=${XDG_CONFIG_HOME:-$HOME/.config}/vmlab/config.wcl
field=pmp_clpc_name

line=$(grep -E "^[[:space:]]*$field[[:space:]]*=" "$from") || {
  echo "add-host-value: $from has no $field" >&2
  exit 1
}

if [ ! -s "$config" ]; then
  mkdir -p "$(dirname "$config")"
  cat "$from" >"$config"
  chmod 600 "$config"
  echo "Made $config with $field."
  exit 0
fi

value() { sed -E 's/^[[:space:]]*[a-z_]+[[:space:]]*=[[:space:]]*//; s/[[:space:]]*$//'; }
if grep -Ev '^[[:space:]]*//' "$config" | grep -q "$field"; then
  old=$(grep -E "^[[:space:]]*$field[[:space:]]*=" "$config" || true)
  if [ "$(value <<<"$old")" = "$(value <<<"$line")" ]; then
    echo "$config has this $field already."
    exit 0
  fi
  echo "add-host-value: $config has another $field. Remove it and run the script again. Nothing was changed." >&2
  exit 1
fi

# The field goes behind the line that opens `apple {`, else into a new apple
# block behind the line that opens `host {`, else into a new host block.
if grep -Eq '^[[:space:]]*apple[[:space:]]*\{[[:space:]]*$' "$config"; then
  into=apple
elif grep -Eq '^[^/]*\<apple[[:space:]]*\{' "$config"; then
  into=
elif grep -Eq '^[[:space:]]*host[[:space:]]*\{[[:space:]]*$' "$config"; then
  into=host
elif grep -Eq '^[^/]*\<host[[:space:]]*\{' "$config"; then
  into=
else
  into=end
fi
if [ -z "$into" ]; then
  echo "add-host-value: the block host or apple in $config is not laid out with its { at the end of a line. Add the $field line of $from to its apple block by hand." >&2
  exit 1
fi

new=$(mktemp)
trap 'rm -f "$new"' EXIT
LINE=$line awk -v into="$into" '
  { print }
  !done && into == "apple" && /^[[:space:]]*apple[[:space:]]*\{[[:space:]]*$/ { print ENVIRON["LINE"]; done = 1 }
  !done && into == "host" && /^[[:space:]]*host[[:space:]]*\{[[:space:]]*$/ {
    print "  apple {\n" ENVIRON["LINE"] "\n  }"; done = 1
  }
  END { if (into == "end") print "\nhost {\n  apple {\n" ENVIRON["LINE"] "\n  }\n}" }
' "$config" >"$new"

# Written in place, so that a link stays a link.
cat "$new" >"$config"
chmod 600 "$config"
echo "Added $field to $config."
