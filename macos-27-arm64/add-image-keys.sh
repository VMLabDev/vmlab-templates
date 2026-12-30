#!/usr/bin/env bash
# add-image-keys.sh FILE: put the image keys in FILE, which vmlab's script
# macos-image-keys.pl wrote on the Mac, into the host configuration of vmlab
# (~/.config/vmlab/config.wcl). It asks nothing and prints no key. A second run
# with the same file changes nothing.
set -euo pipefail
umask 077

keys=${1:?usage: add-image-keys.sh FILE}
config=${XDG_CONFIG_HOME:-$HOME/.config}/vmlab/config.wcl

lines=$(mktemp)
new=$(mktemp)
trap 'rm -f "$lines" "$new"' EXIT

grep -E '^[[:space:]]*image_key[[:space:]]' "$keys" >"$lines" || {
  echo "add-image-keys: $keys has no image_key line" >&2
  exit 1
}

if [ ! -s "$config" ]; then
  mkdir -p "$(dirname "$config")"
  cat "$keys" >"$config"
  chmod 600 "$config"
  echo "Made $config with $(wc -l <"$lines") image keys."
  exit 0
fi

if ! grep -qvxFf "$config" "$lines"; then
  echo "$config has these image keys already."
  exit 0
fi

# The same release and image twice is an error of the host configuration.
labels='image_key[[:space:]]+"[^"]+"[[:space:]]+"[^"]+"'
names() { grep -Eo "^[[:space:]]*$labels" "$1" | tr -s '[:blank:]' ' ' | sed 's/^ //' | sort -u; }
if both=$(comm -12 <(names "$config") <(names "$lines")) && [ -n "$both" ]; then
  echo "add-image-keys: $config has another line for:" >&2
  echo "$both" >&2
  echo "Remove these lines from it and run the script again. Nothing was changed." >&2
  exit 1
fi

# The keys go behind the line that opens `apple {`, else into a new apple block
# behind the line that opens `host {`, else into a new host block at the end.
if grep -Eq '^[[:space:]]*apple[[:space:]]*\{[[:space:]]*$' "$config"; then
  into=apple
elif grep -Eq '(^|[[:space:]{])apple[[:space:]]*\{' "$config"; then
  into=
elif grep -Eq '^[[:space:]]*host[[:space:]]*\{[[:space:]]*$' "$config"; then
  into=host
elif grep -Eq '(^|[[:space:]])host[[:space:]]*\{' "$config"; then
  into=
else
  into=end
fi
if [ -z "$into" ]; then
  echo "add-image-keys: the block host or apple in $config is not laid out with its { at the end of a line." >&2
  echo "Add the image_key lines of $keys to its apple block by hand." >&2
  exit 1
fi

awk -v into="$into" -v lines="$lines" '
  function keys(  line) { while ((getline line < lines) > 0) print line; close(lines) }
  { print }
  !done && into == "apple" && /^[[:space:]]*apple[[:space:]]*\{[[:space:]]*$/ { keys(); done = 1 }
  !done && into == "host" && /^[[:space:]]*host[[:space:]]*\{[[:space:]]*$/ {
    print "  apple {"; keys(); print "  }"; done = 1
  }
  END { if (into == "end") { print "\nhost {\n  apple {"; keys(); print "  }\n}" } }
' "$config" >"$new"

# Written in place, so that a link stays a link.
cat "$new" >"$config"
chmod 600 "$config"
echo "Added $(wc -l <"$lines") image keys to $config."
