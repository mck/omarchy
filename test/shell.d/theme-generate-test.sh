#!/bin/bash

source "$(dirname "$0")/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

export HOME="$test_tmp/home"
export OMARCHY_PATH="$ROOT"
mkdir -p "$HOME"

generate="$ROOT/bin/omarchy-theme-generate"
theme_color="$ROOT/bin/omarchy-theme-color"

canonical_keys=(
  mode accent selection muted
  background dark_background darker_background lighter_background
  foreground dark_foreground light_foreground bright_foreground
  red yellow orange green cyan blue magenta brown
  bright_red bright_yellow bright_green bright_cyan bright_blue bright_magenta
)

value_of() {
  awk -F'"' -v key="$2" '$1 ~ "^" key " *= *" { print $2; exit }' "$1"
}

contrast_ratio() {
  awk -v hex1="${1#\#}" -v hex2="${2#\#}" '
    function hexval(c) { return index("0123456789abcdef", tolower(c)) - 1 }
    function pair(h, i) { return hexval(substr(h, i, 1)) * 16 + hexval(substr(h, i + 1, 1)) }
    function lin(c,  cs) { cs = c / 255; return cs <= 0.03928 ? cs / 12.92 : ((cs + 0.055) / 1.055) ^ 2.4 }
    function luminance(h) { return 0.2126 * lin(pair(h, 1)) + 0.7152 * lin(pair(h, 3)) + 0.0722 * lin(pair(h, 5)) }
    BEGIN {
      l1 = luminance(hex1); l2 = luminance(hex2)
      hi = l1 > l2 ? l1 : l2; lo = l1 > l2 ? l2 : l1
      printf "%.2f\n", (hi + 0.05) / (lo + 0.05)
    }
  '
}

at_least() {
  awk -v a="$1" -v b="$2" 'BEGIN { exit !(a >= b) }'
}

dark="$test_tmp/dark.toml"
"$generate" mine --accent "#7aa2f7" --stdout >"$dark" || fail "generator writes a dark theme to stdout"

for key in "${canonical_keys[@]}"; do
  value=$(value_of "$dark" "$key")
  [[ -n $value ]] || fail "generated theme defines $key"
  if [[ $key != "mode" ]]; then
    [[ $value =~ ^#[0-9a-f]{6}$ ]] || fail "generated $key is a six digit hex color" "$key = $value"
  fi
done
[[ $(value_of "$dark" mode) == "dark" ]] || fail "accent alone defaults to a dark theme"
[[ $(value_of "$dark" accent) == "#7aa2f7" ]] || fail "generated accent keeps the seed verbatim"
[[ $(value_of "$dark" blue) == "#7aa2f7" ]] || fail "a blue accent becomes the blue hue verbatim"
pass "generator derives every canonical key from one accent"

background=$(value_of "$dark" background)
ratio=$(contrast_ratio "$(value_of "$dark" foreground)" "$background")
at_least "$ratio" 7 || fail "generated foreground clears 7:1 against background" "got $ratio:1"
ratio=$(contrast_ratio "$(value_of "$dark" muted)" "$background")
at_least "$ratio" 3 || fail "generated muted clears 3:1 against background" "got $ratio:1"
for key in red yellow orange green cyan blue magenta brown; do
  ratio=$(contrast_ratio "$(value_of "$dark" "$key")" "$background")
  at_least "$ratio" 3 || fail "generated $key clears 3:1 against background" "got $ratio:1"
done
ratio=$(contrast_ratio "$(value_of "$dark" bright_foreground)" "$(value_of "$dark" selection)")
at_least "$ratio" 4.5 || fail "generated selection keeps bright_foreground readable" "got $ratio:1"
pass "generated dark theme meets its contrast targets"

"$generate" mine --accent "#7aa2f7" --stdout >"$test_tmp/dark-again.toml"
[[ $(cat "$dark") == $(cat "$test_tmp/dark-again.toml") ]] || fail "generation is deterministic for the same seed"
pass "generator is deterministic"

light="$test_tmp/light.toml"
"$generate" paper --accent "#d08a3e" --mode light --stdout >"$light" || fail "generator writes a light theme"
[[ $(value_of "$light" mode) == "light" ]] || fail "--mode light is honored"
[[ $("$theme_color" --file "$light" mode) == "light" ]] || fail "resolver reads the generated light theme as light"
ratio=$(contrast_ratio "$(value_of "$light" foreground)" "$(value_of "$light" background)")
at_least "$ratio" 7 || fail "generated light foreground clears 7:1" "got $ratio:1"
resolved=$("$theme_color" --file "$light" --all 2>"$test_tmp/resolver.err")
[[ ! -s $test_tmp/resolver.err ]] || fail "resolver accepts the generated theme without warnings" "$(cat "$test_tmp/resolver.err")"
grep -q $'^blue\t#' <<<"$resolved" || fail "resolver exposes generated hues"
pass "generator writes light themes the resolver accepts"

"$generate" mine --accent "#7aa2f7" >"$test_tmp/stdout.txt" || fail "generator installs into the user themes directory"
[[ -f $HOME/.config/omarchy/themes/mine/colors.toml ]] || fail "generated theme lands in ~/.config/omarchy/themes/<name>"
grep -q 'omarchy theme set mine' "$test_tmp/stdout.txt" || fail "generator tells the user how to apply the theme"
if "$generate" mine --accent "#7aa2f7" >/dev/null 2>&1; then
  fail "generator refuses to overwrite an existing theme"
fi
pass "generator installs user themes without clobbering"

if "$generate" bad --accent "#12345" --stdout >/dev/null 2>&1; then
  fail "generator rejects an invalid accent"
fi
if "$generate" bad --stdout >/dev/null 2>&1; then
  fail "generator requires an accent"
fi
if "$generate" bad --accent "#7aa2f7" --mode dusk --stdout >/dev/null 2>&1; then
  fail "generator rejects an unknown mode"
fi
pass "generator rejects bad input"
