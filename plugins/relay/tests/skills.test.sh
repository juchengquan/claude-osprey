#!/bin/bash
# Checks the relay skills' text against itself, without a model: every relative link
# resolves, every gate.sh subcommand named in the docs is one gate.sh defines and every
# one it defines is named somewhere, each SKILL.md's frontmatter names its directory with
# a description, each SKILL.md is short enough to survive a compaction, settings.md's table
# and template name the same settings, and every reference file is reachable from a
# SKILL.md. Reads only; changes nothing.
#
# usage: plugins/relay/tests/skills.test.sh
set -u
here="$(cd "$(dirname "$0")" && pwd)"
skills="$(cd "$here/../skills" && pwd)"
gate="$skills/build-issue/gate.sh"
failed=0
fail() { echo "✗ $1"; failed=$((failed + 1)); }

md=$(find "$skills" -name '*.md' | sort)
norm() { (cd "$(dirname "$1")" && printf '%s/%s\n' "$(pwd)" "$(basename "$1")"); }

# The link targets in one file: fenced code, inline code, titles, anchors, empty targets
# and other schemes dropped. A target may hold one level of parentheses, as a(b).md does; links
# may be inline ("](t)"), reference definitions ("[x]: t") or HTML ("href=\"t\"").
links() {
  [ -n "$1" ] || return 0
  awk '/^[ \t]*(```|~~~)/ { fence = !fence; next } !fence { print }' "$1" |
  sed -e 's/`[^`]*`//g' |
  grep -oE '\]\(([^()]|\([^()]*\))*\)|^[[:space:]]*\[[^]]+\]:[[:space:]]*[^[:space:]]+|href="[^"]+"' |
  sed -e 's/^](//' -e 's/)$//' -e 's/^[[:space:]]*\[[^]]*\]:[[:space:]]*//' -e 's/^href="//' -e 's/"$//' \
    -e 's/[[:space:]]*"[^"]*"$//' -e "s/[[:space:]]*'[^']*'\$//" -e 's/#.*$//' |
  grep -vE '^https?://|^mailto:|^[a-z]+:|^$'
}

echo "links"
bad=$(while IFS= read -r f; do
  d=$(dirname "$f")
  links "$f" | while IFS= read -r t; do
    [ "${t#/}" = "$t" ] || continue
    [ -e "$d/$t" ] || echo "${f#"$skills"/}: $t"
  done
done <<<"$md")
while IFS= read -r b; do [ -n "$b" ] && fail "a link goes nowhere: $b"; done <<<"$bad"

echo "gate.sh"
defined=$(sed -n '/^case .*\$cmd.* in$/,/^esac$/p' "$gate" | grep -oE '^[a-z][a-z-]*\)' | tr -d ')')
named=$(grep -rhoE 'gate\.sh [a-z][a-z-]*' "$skills" --include='*.md' | sed 's/^gate\.sh //' | sort -u)
for c in $named; do
  grep -qx "$c" <<<"$defined" || fail "the docs name gate.sh $c, which gate.sh does not define"
done
for c in $defined; do
  grep -qx "$c" <<<"$named" || fail "gate.sh defines $c, which no doc names"
done

echo "frontmatter"
while IFS= read -r f; do
  [ "$(basename "$f")" = SKILL.md ] || continue
  d=$(basename "$(dirname "$f")")
  fm=$(sed -n '/^---$/,/^---$/p' "$f")
  name=$(sed -n 's/^name:[[:space:]]*//p' <<<"$fm" | head -1 | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\\(.*\\)'\$/\1/")
  desc=$(awk '
    /^description:[ \t]*/ {
      d = $0; sub(/^description:[ \t]*/, "", d)
      if (d ~ /^[>|][+-]?$/) { block = 1; next }
      print d; exit
    }
    block && /^[ \t]+[^ \t]/ { sub(/^[ \t]+/, ""); print; exit }
    block && /^[^ \t]/ { exit }' <<<"$fm")
  [ "$name" = "$d" ] || fail "$d/SKILL.md: name is '$name', not '$d'"
  [ -n "$desc" ] || fail "$d/SKILL.md: no description in its frontmatter"
done <<<"$md"

echo "size"
# After a compaction Claude Code keeps the first 20,000 characters of a skill: the line naming its
# directory, the body, then its arguments. What is over is cut from the end. The limit leaves about
# 2,000 for the two around the body. Bytes, because a character count depends on the locale;
# a body with no final newline counts as one byte more.
limit=18000
while IFS= read -r f; do
  [ "$(basename "$f")" = SKILL.md ] || continue
  size=$(awk 'n >= 2 { print } /^---$/ { n++ }' "$f" | wc -c | tr -d ' ')
  [ "$size" -gt 0 ] || fail "$(basename "$(dirname "$f")")/SKILL.md: its body measured empty"
  [ "$size" -le "$limit" ] ||
    fail "$(basename "$(dirname "$f")")/SKILL.md: its body is $size bytes, over $limit; move what only some runs need into a file beside it"
done <<<"$md"

echo "settings"
settings_md="$skills/build-issue/settings.md"
# The lines of one "## <heading>" section, up to the next "## " heading outside a fence
# (the template holds a whole "## Building issues" section of its own).
section() {
  awk -v h="## $1" '
    !on && index($0, h) == 1 { on = 1; next }
    on && /^[ \t]*(```|~~~)/ { fence = !fence; print; next }
    on && !fence && /^## / { exit }
    on { print }' "$settings_md"
}
table=$(section "The settings" | sed -n 's/^| \*\*\([^*]*\)\*\* |.*$/\1/p' | sort)
template=$(section "Template" | sed -n 's/^- \*\*\([^*]*\):\*\*.*$/\1/p' | sort)
[ -n "$table" ] || fail "settings.md: the settings table parsed empty, so nothing was compared"
[ -n "$template" ] || fail "settings.md: the template parsed empty, so nothing was compared"
while IFS= read -r s; do
  [ -n "$s" ] || continue
  grep -qxF "$s" <<<"$template" || fail "settings.md: the table has '$s', the template does not"
done <<<"$table"
while IFS= read -r s; do
  [ -n "$s" ] || continue
  grep -qxF "$s" <<<"$table" || fail "settings.md: the template has '$s', the table does not"
done <<<"$template"

echo "reachable"
seen=$'\n'
queue=''
for f in $md; do [ "$(basename "$f")" = SKILL.md ] && queue="$queue$f"$'\n'; done
while [ -n "$queue" ]; do
  f=${queue%%$'\n'*}
  queue=${queue#"$f"$'\n'}
  n=$(norm "$f")
  grep -qxF "$n" <<<"$seen" && continue
  seen="$seen$n"$'\n'
  d=$(dirname "$f")
  more=$(links "$f" | while IFS= read -r t; do
    [ "${t#/}" = "$t" ] || continue
    p=$d/$t
    [ -f "$p" ] && [ "${p##*.}" = md ] && norm "$p"
  done | grep -v '^$')
  [ -n "$more" ] && queue="$queue$more"$'\n'
done
while IFS= read -r f; do
  n=$(norm "$f")
  grep -qxF "$n" <<<"$seen" || fail "${f#"$skills"/} is not reachable from any SKILL.md"
done <<<"$md"

[ $failed = 0 ] && echo "all passed" || echo "FAILED"
exit $failed
