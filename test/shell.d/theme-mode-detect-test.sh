#!/bin/bash

source "$(dirname "$0")/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

theme_color="$ROOT/bin/omarchy-theme-color"

detect_mode() {
  local background="$1"
  local dir="$test_tmp/$2"

  mkdir -p "$dir"
  printf 'background = "%s"\nforeground = "#c0c0c0"\n' "$background" >"$dir/colors.toml"
  bash "$theme_color" --file "$dir/colors.toml" mode
}

[[ $(detect_mode "#1a1b26" near-black) == dark ]] || fail "near-black background detects dark"
[[ $(detect_mode "#fffcf0" near-white) == light ]] || fail "near-white background detects light"

# A saturated blue sums to 383 in raw R+G+B, just past the old 382 threshold,
# while its relative luminance is 0.12. Blue is the channel the eye weighs
# least, so the raw sum called this background light.
[[ $(detect_mode "#4040ff" saturated-blue) == dark ]] || fail "saturated blue background detects dark by luminance"

# Mid gray at 50% sits at luminance 0.21 and must stay dark.
[[ $(detect_mode "#808080" mid-gray) == dark ]] || fail "mid-gray background detects dark"

mkdir -p "$test_tmp/explicit"
printf 'mode = "light"\nbackground = "#1a1b26"\n' >"$test_tmp/explicit/colors.toml"
[[ $(bash "$theme_color" --file "$test_tmp/explicit/colors.toml" mode) == light ]] || fail "explicit mode key wins over detection"

mkdir -p "$test_tmp/marker"
printf 'background = "#1a1b26"\n' >"$test_tmp/marker/colors.toml"
touch "$test_tmp/marker/light.mode"
[[ $(bash "$theme_color" --file "$test_tmp/marker/colors.toml" mode) == light ]] || fail "light.mode marker wins over detection"

pass "theme mode detection uses relative luminance"
