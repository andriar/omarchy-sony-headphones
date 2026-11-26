#!/usr/bin/env bash
# Runs scripts/sony.sh against tests/fake-sonyeq.sh (no headset needed), and feeds what comes out
# through Model.js with node, so the contract between sonyeq's JSON and the widget is tested end to end.
# Run with: tests/scripts.test.sh
set -u
cd "$(dirname "$0")/.." || exit 1

pass=0; fail=0
ok()  { pass=$((pass + 1)); echo "PASS $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1${2:+  ($2)}"; }
check() { # check <description> <expected> <actual>
  if [[ $2 == "$3" ]]; then ok "$1"; else bad "$1" "got '$3', want '$2'"; fi
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export FAKE_SONYEQ_STATE="$work/state"
fake="$PWD/tests/fake-sonyeq.sh"
bash_bin=$(command -v bash)

sony() { SONYEQ_BIN="$fake" bash scripts/sony.sh "$@"; }

# Parse a sonyeq answer with Model.js and print "state|name|battery|mode|preset|bands".
parse() { # parse <exit code> <text>
  node -e '
    const fs = require("fs");
    const src = fs.readFileSync("Model.js", "utf8").replace(/^\.pragma library\s*$/m, "");
    const M = new Function(src + "\nreturn { parseStatus };")();
    const s = M.parseStatus(process.argv[2], Number(process.argv[1]));
    const bands = s.eq ? s.eq.bands.map(b => b.name + "=" + b.db).join(",") : "-";
    console.log([s.state, s.name || "-", s.battery ? s.battery.percent : "-", s.ncasm ? s.ncasm.mode + ":" + s.ncasm.level + ":" + s.ncasm.voice : "-", s.eq ? s.eq.preset : "-", bands].join("|"));
  ' "$1" "$2"
}

# ---- sonyeq not installed: no SONYEQ_BIN, a PATH that holds only `timeout`, an empty HOME ----
mkdir -p "$work/empty" "$work/home"
ln -s "$(command -v timeout)" "$work/empty/timeout"
out=$(env -i PATH="$work/empty" HOME="$work/home" "$bash_bin" scripts/sony.sh --json status); code=$?
check "missing: exit code 127" "127" "$code"
check "missing: parsed as missing" "missing|-|-|-|-|-" "$(parse "$code" "$out")"

# ---- found in ~/.local/bin although the shell's PATH does not have it ----
mkdir -p "$work/home/.local/bin"
printf '#!/bin/sh\necho found-in-local-bin\n' > "$work/home/.local/bin/sonyeq"; chmod +x "$work/home/.local/bin/sonyeq"
out=$(env -i PATH="$work/empty" HOME="$work/home" "$bash_bin" scripts/sony.sh status); code=$?
check "found in ~/.local/bin without PATH" "found-in-local-bin" "$out"

# ---- a normal session ----
out=$(sony --json status); code=$?
check "status: exit 0" "0" "$code"
check "status: parsed (band order as reported)" "ready|WH-1000XM5|84|nc:10:false|off|clear-bass=0,400=0,1k=0,2.5k=0,6.3k=0,16k=0" "$(parse "$code" "$out")"

out=$(sony --json anc ambient --level 15 --voice on); code=$?
check "anc ambient: exit 0" "0" "$code"
check "anc ambient: answer" '{"mode": "ambient", "level": 15, "voice": true}' "$out"
check "anc ambient: shows in the next status" "ready|WH-1000XM5|84|ambient:15:true|off|clear-bass=0,400=0,1k=0,2.5k=0,6.3k=0,16k=0" "$(parse 0 "$(sony --json status)")"

sony --json anc off >/dev/null
check "anc off: shows in the next status" "off:15:true" "$(parse 0 "$(sony --json status)" | cut -d'|' -f4)"

sony preset bass >/dev/null
check "preset: shows in the next status" "bass" "$(parse 0 "$(sony --json status)" | cut -d'|' -f5)"

sony set clear-bass=5 16k=-2 >/dev/null
st=$(parse 0 "$(sony --json status)")
check "set: levels written, preset becomes custom" "custom|clear-bass=5,400=0,1k=0,2.5k=0,6.3k=0,16k=-2" "$(echo "$st" | cut -d'|' -f5,6)"

# ---- failures ----
out=$(sony --json anc --level 99); code=$?
check "anc out of range: exit 1" "1" "$code"
msg=$(node -e '
  const src = require("fs").readFileSync("Model.js", "utf8").replace(/^\.pragma library\s*$/m, "");
  console.log(new Function(src + "\nreturn { errorMessage };")().errorMessage(process.argv[1], ""));
' "$out")
check "anc out of range: message from stdout JSON" "ambient level 99 out of range 1..20" "$msg"

err=$(sony preset explode 2>&1 >/dev/null); code=$?
check "preset refused: exit 1" "1" "$code"
msg=$(node -e '
  const src = require("fs").readFileSync("Model.js", "utf8").replace(/^\.pragma library\s*$/m, "");
  console.log(new Function(src + "\nreturn { errorMessage };")().errorMessage("", process.argv[1]));
' "$err")
check "preset refused: message from stderr" "preset 0x99 is not offered by this headset" "$msg"

out=$(FAKE_SONYEQ_MODE=disconnected sony --json status); code=$?
check "disconnected: exit 1" "1" "$code"
check "disconnected: parsed" "disconnected" "$(parse "$code" "$out" | cut -d'|' -f1)"

out=$(FAKE_SONYEQ_MODE=busy sony --json status); code=$?
check "busy: parsed" "busy" "$(parse "$code" "$out" | cut -d'|' -f1)"

out=$(FAKE_SONYEQ_MODE=nofeatures sony --json status); code=$?
check "headset without noise control or equalizer" "ready|WH-1000XM5|84|-|-|-" "$(parse "$code" "$out")"

out=$(FAKE_SONYEQ_MODE=slow SONY_TIMEOUT=1 sony --json status); code=$?
check "timeout: exit 124" "124" "$code"
check "timeout: parsed as an error" "error" "$(parse "$code" "$out" | cut -d'|' -f1)"

# ---- arguments reach sonyeq untouched (no shell in between) ----
: > "$work/state/calls"
sony preset 'a b; touch '"$work"'/pwned' >/dev/null 2>&1
check "arguments are not run by a shell" "no" "$([[ -e $work/pwned ]] && echo yes || echo no)"
check "arguments arrive as one word" "preset a b; touch $work/pwned" "$(tail -n1 "$work/state/calls")"

echo
echo "$pass passed, $fail failed"
exit $((fail > 0))
