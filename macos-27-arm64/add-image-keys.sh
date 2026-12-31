#!/usr/bin/env bash
# add-image-keys.sh FILE: put the keys and the values in FILE, which vmlab's
# script macos-image-keys.pl wrote on the Mac, into the host configuration of
# vmlab (~/.config/vmlab/config.wcl). It asks nothing and prints names only, no
# key and no value. What the configuration has already stays. When it has
# another value for a field, the script names the field and changes nothing.
set -euo pipefail
umask 077
export LC_ALL=C

file=${1:?usage: add-image-keys.sh FILE}
config=${XDG_CONFIG_HOME:-$HOME/.config}/vmlab/config.wcl
[ -r "$file" ] || { echo "add-image-keys: cannot read $file" >&2; exit 1; }

old=$config
[ -s "$config" ] || old=/dev/null
new=$(mktemp)
trap 'rm -f "$new"' EXIT

# Reads both files, writes the new configuration to `new` and the names to the
# standard output. Exit 3: the configuration has everything already.
status=0
awk -v new="$new" -v config="$config" '
  function slurp(path,   text, line) {
    while ((getline line < path) > 0) text = text line "\n"
    close(path)
    return text
  }

  # Fills value[which, name] with the strings in host { apple { } }: a field by
  # its name, an image_key by its two labels. Sets at["host"] and at["apple"]
  # to the place behind the { of each block. Returns 0 when a { or } is missing.
  function parse(text, which,   i, n, c, rest, depth, path, head, name, token) {
    n = length(text); depth = 0; path[0] = ""; head = ""
    delete at
    for (i = 1; i <= n; i += length(token)) {
      c = substr(text, i, 1); token = c
      if (c == "\n") { head = ""; continue }
      if (c ~ /[ \t\r]/) continue
      if (c == "/" && substr(text, i, 2) == "//") {
        rest = substr(text, i); token = substr(rest, 1, index(rest, "\n") - 1); continue
      }
      if (c == "/" && substr(text, i, 2) == "/*") {
        rest = substr(text, i + 2)
        if (!index(rest, "*/")) return 0
        token = substr(text, i, index(rest, "*/") + 3); continue
      }
      if (c == "{") {
        depth++; path[depth] = path[depth - 1] "/" head; head = ""
        if (path[depth] == "/host" && !("host" in at)) at["host"] = i + 1
        if (path[depth] == "/host/apple" && !("apple" in at)) at["apple"] = i + 1
        continue
      }
      if (c == "}") { if (--depth < 0) return 0; head = ""; continue }
      rest = substr(text, i)
      if (c == "\"") {
        if (!match(rest, /^"([^"\\\n]|\\.)*"/)) return 0
      } else if (!match(rest, /^[A-Za-z0-9_.]+/)) RLENGTH = 1
      token = substr(rest, 1, RLENGTH)
      if (head !~ / =$/) { head = head (head == "" ? "" : " ") token; continue }
      # The value of a field ends the field.
      name = substr(head, 1, length(head) - 2); head = ""
      if (path[depth] ~ /^\/host\/apple\/image_key / && name == "key") name = substr(path[depth], 13)
      else if (path[depth] != "/host/apple") continue
      if (!((which, name) in value)) { count[which]++; names[which, count[which]] = name }
      value[which, name] = token
    }
    return depth == 0
  }

  # 0a and A are one hexadecimal number.
  function same(name, a, b) {
    if (name == "dcp_interface") {
      a = tolower(a); b = tolower(b); sub(/^"0+/, "\"", a); sub(/^"0+/, "\"", b)
    }
    return a "" == b ""
  }

  function fail(text) { print "add-image-keys: " text > "/dev/stderr"; exit 1 }

  BEGIN {
    file = ARGV[1]; old = ARGV[2]
    if (!parse(slurp(file), "file")) fail(file " is damaged: a quote or a brace is missing.")
    if (!count["file"]) fail(file " has no key and no value for the block apple.")
    text = slurp(old)
    if (!parse(text, "config")) fail("a quote or a brace is missing in " config ". Nothing was changed.")

    for (i = 1; i <= count["file"]; i++) {
      name = names["file", i]
      if (!(("config", name) in value)) {
        add = add "\n    " (name ~ /^image_key / ? name " { key = " value["file", name] " }" : name " = " value["file", name])
        said = said "added " name "\n"
      } else if (same(name, value["config", name], value["file", name])) said = said "kept " name "\n"
      else other = other "\n  " name
    }
    if (other != "")
      fail(config " has another value for:" other "\nCompare it with " file ", remove the wrong one and run the script again. Nothing was changed.")
    printf "%s", said
    if (add == "") exit 3

    if ("apple" in at) place = at["apple"]
    else if ("host" in at) { place = at["host"]; add = "\n  apple {" add "\n  }" }
    else {
      place = length(text) + 1
      add = (text == "" ? "import <vmlab-host.wcl>\n" : "") "\nhost {\n  apple {" add "\n  }\n}\n"
    }
    rest = substr(text, place)
    if (rest !~ /^[ \t\r]*\n/ && rest != "") add = add "\n    "
    printf "%s%s%s", substr(text, 1, place - 1), add, rest > new
  }
' "$file" "$old" || status=$?

case $status in
  0) ;;
  3) echo "$config has everything of $file already."; exit 0 ;;
  *) exit 1 ;;
esac

# Written in place, so that a link stays a link.
mkdir -p "$(dirname "$config")"
cat "$new" >"$config"
chmod 600 "$config"
echo "Wrote $config."
