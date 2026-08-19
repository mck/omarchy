#!/bin/bash

source "$(dirname "$0")/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

export HOME="$test_tmp/home"
export OMARCHY_PATH="$ROOT"
mkdir -p "$HOME/.config/omarchy/themes"

lint="$ROOT/bin/omarchy-dev-theme-lint"

write_theme() {
  local name="$1"
  local dir="$test_tmp/$name"

  mkdir -p "$dir"
  cat >"$dir/colors.toml"
  printf '%s' "$dir"
}

# A legible dark theme: foreground 8.1:1, muted 4.6:1, ramps ordered.
legible=$(write_theme legible <<'TOML'
mode = "dark"
accent = "#7aa2f7"
selection = "#292e42"
muted = "#8089b0"
background = "#1a1b26"
dark_background = "#13141c"
darker_background = "#0e0e14"
lighter_background = "#24283b"
foreground = "#a9b1d6"
dark_foreground = "#565f89"
light_foreground = "#b4bee6"
bright_foreground = "#c0caf5"
red = "#f7768e"
yellow = "#e0af68"
orange = "#eb927b"
green = "#9ece6a"
cyan = "#449dab"
blue = "#7aa2f7"
magenta = "#ad8ee6"
brown = "#75493d"
bright_red = "#ff7a93"
bright_yellow = "#ff9e64"
bright_green = "#b9f27c"
bright_cyan = "#0db9d7"
bright_blue = "#7da6ff"
bright_magenta = "#bb9af7"
TOML
)

output=$("$lint" "$legible/colors.toml") || fail "legible theme exits 0" "$output"
grep -q '^PASS  foreground vs background .* = 8\.1:1' <<<"$output" || fail "lint prints the foreground contrast ratio" "$output"
grep -q '^PASS  muted vs background' <<<"$output" || fail "lint passes legible muted text" "$output"
grep -q '^PASS  foreground ramp order' <<<"$output" || fail "lint passes an ordered foreground ramp" "$output"
grep -q '^PASS  mode sanity .*declared=dark matches derived=dark' <<<"$output" || fail "lint checks declared mode against luminance" "$output"
grep -q '^PASS  missing key .*all 26 canonical keys' <<<"$output" || fail "lint reports a fully defined theme" "$output"
pass "lint passes a legible dark theme"

# Dim muted text and a light_foreground quieter than dark_foreground only warn.
dim=$(write_theme dim <<'TOML'
mode = "dark"
accent = "#7aa2f7"
selection = "#292e42"
muted = "#414868"
background = "#1a1b26"
dark_background = "#13141c"
darker_background = "#0e0e14"
lighter_background = "#24283b"
foreground = "#a9b1d6"
dark_foreground = "#565f89"
light_foreground = "#3a3f5a"
bright_foreground = "#c0caf5"
red = "#f7768e"
yellow = "#e0af68"
green = "#9ece6a"
cyan = "#449dab"
blue = "#7aa2f7"
magenta = "#ad8ee6"
TOML
)

output=$("$lint" "$dim") || fail "warnings alone exit 0" "$output"
grep -q '^WARN  muted vs background .* = 1\.9:1 (need >= 3)' <<<"$output" || fail "lint warns on dim muted text with the ratio" "$output"
grep -q '^WARN  foreground ramp order .*light_foreground .*falls outside' <<<"$output" || fail "lint warns on a foreground stop outside the ramp" "$output"
grep -q '^INFO  missing key' <<<"$output" || fail "lint reports keys taken from resolver fallbacks" "$output"
grep -q 'orange' <<<"$output" || fail "lint names the fallback-derived keys" "$output"
pass "lint warns on dim muted text and ramp inversion"

if "$lint" --strict "$dim" >/dev/null 2>&1; then
  fail "strict mode turns warnings into a failing exit"
fi
output=$("$lint" --strict "$dim")
grep -q '^FAIL  muted vs background' <<<"$output" || fail "strict mode promotes WARN lines to FAIL" "$output"
pass "strict mode fails on warnings"

# Light themes keep the two dark stops below background and skip lighter_background.
light=$(write_theme light <<'TOML'
mode = "light"
accent = "#205ea6"
selection = "#e6e4d9"
muted = "#6f6e69"
background = "#f2f0e5"
dark_background = "#e6e4d9"
darker_background = "#dad8ce"
lighter_background = "#fffcf0"
foreground = "#1c1b1a"
dark_foreground = "#6f6e69"
light_foreground = "#100f0f"
bright_foreground = "#100f0f"
red = "#af3029"
yellow = "#ad8301"
green = "#66800b"
cyan = "#24837b"
blue = "#205ea6"
magenta = "#a02f6f"
TOML
)

output=$("$lint" "$light") || fail "legible light theme exits 0" "$output"
grep -q '^PASS  background ramp order' <<<"$output" || fail "lint accepts a light theme whose dark stops sit below background" "$output"
grep -q '^PASS  mode sanity .*declared=light matches derived=light' <<<"$output" || fail "lint derives light mode from a bright background" "$output"
pass "lint handles light themes"

# Text that cannot be read is a hard failure.
broken=$(write_theme broken <<'TOML'
mode = "dark"
background = "#1a1b26"
foreground = "#2a2b36"
TOML
)

if "$lint" "$broken" >/dev/null 2>&1; then
  fail "illegible foreground exits 1"
fi
output=$("$lint" "$broken" || true)
grep -q '^FAIL  foreground vs background' <<<"$output" || fail "lint fails illegible foreground text" "$output"
pass "lint fails illegible text"

# Themes resolve by user theme name, theme directory, and file path.
cp -R "$legible" "$HOME/.config/omarchy/themes/mine"
"$lint" mine >/dev/null || fail "lint resolves a user theme by name"
"$lint" "$legible" >/dev/null || fail "lint resolves a theme directory"
if "$lint" no-such-theme >/dev/null 2>&1; then
  fail "lint rejects an unknown theme"
fi
pass "lint resolves themes by name, directory, and file"

"$lint" --all >"$test_tmp/all.txt" 2>&1 || true
grep -q '^== summary ==' "$test_tmp/all.txt" || fail "--all prints a summary table" "$(cat "$test_tmp/all.txt")"
grep -q '^TOTAL ' "$test_tmp/all.txt" || fail "--all prints totals" "$(cat "$test_tmp/all.txt")"
pass "lint audits every shipped theme with --all"
