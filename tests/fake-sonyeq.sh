#!/usr/bin/env bash
# A small stand-in for sonyeq, so the widget and its scripts can be tested without a headset.
# It keeps its state in $FAKE_SONYEQ_STATE (a folder) and prints the same JSON as the real tool.
#
#   FAKE_SONYEQ_MODE=disconnected   behave like "no paired headset"
#   FAKE_SONYEQ_MODE=busy           behave like "another program is still talking to the headset"
#   FAKE_SONYEQ_MODE=slow           sleep 30 seconds (to test the timeout)
#   FAKE_SONYEQ_MODE=nofeatures     a headset without noise control or an equalizer
#   FAKE_SONYEQ_DELAY=1             seconds each change (anc, preset, set) takes, to test queueing
#
# All data is made up: a model name and a battery level, nothing that identifies a device.
set -u
state=${FAKE_SONYEQ_STATE:?set FAKE_SONYEQ_STATE to a folder}
mkdir -p "$state"
[[ -f $state/mode ]] || echo nc > "$state/mode"
[[ -f $state/level ]] || echo 10 > "$state/level"
[[ -f $state/voice ]] || echo false > "$state/voice"
[[ -f $state/preset ]] || echo off > "$state/preset"
[[ -f $state/bands ]] || printf '%s\n' "clear-bass=0" "400=0" "1k=0" "2.5k=0" "6.3k=0" "16k=0" > "$state/bands"
echo "$*" >> "$state/calls"

json=0
if [[ ${1:-} == --json ]]; then json=1; shift; fi

fail() { # fail <message> <disconnected: true|false>
  if ((json)); then printf '{"error": "%s", "disconnected": %s}\n' "$1" "$2"; else echo "sonyeq: $1" >&2; fi
  exit 1
}

case ${FAKE_SONYEQ_MODE:-ok} in
  disconnected) fail "no paired Sony headset found; pair it in Bluetooth settings first" true ;;
  busy) fail "another program is still talking to the headset; try again" false ;;
  slow) sleep 30 ;;
esac

levels_json() {
  local out="" name db
  while IFS='=' read -r name db; do out+="${out:+, }\"$name\": $db"; done < "$state/bands"
  printf '{%s}' "$out"
}

ncasm_json() { printf '{"mode": "%s", "level": %s, "voice": %s}' "$(<"$state/mode")" "$(<"$state/level")" "$(<"$state/voice")"; }

case ${1:-} in anc|preset|set) [[ -n ${FAKE_SONYEQ_DELAY:-} ]] && sleep "$FAKE_SONYEQ_DELAY" ;; esac

case ${1:-} in
  status)
    if [[ ${FAKE_SONYEQ_MODE:-ok} == nofeatures ]]; then
      echo '{"name": "WH-1000XM5", "battery": {"percent": 84, "charging": "not charging"}, "ncasm": null, "eq": null}'
    else
      printf '{"name": "WH-1000XM5", "battery": {"percent": %s, "charging": "not charging"}, "ncasm": %s, "eq": {"preset": "%s", "levels": %s}}\n' \
        "${FAKE_SONYEQ_BATTERY:-84}" "$(ncasm_json)" "$(<"$state/preset")" "$(levels_json)"
    fi ;;
  anc)
    shift
    while (($#)); do
      case $1 in
        nc|ambient|off) echo "$1" > "$state/mode" ;;
        --level)
          (($2 >= 1 && $2 <= 20)) || fail "ambient level $2 out of range 1..20" false
          echo "$2" > "$state/level"; shift ;;
        --voice) [[ $2 == on ]] && echo true > "$state/voice" || echo false > "$state/voice"; shift ;;
      esac
      shift
    done
    ((json)) && ncasm_json && echo ;;
  preset)
    ((json)) && fail "--json is supported for status and anc" false
    [[ ${2:-} == explode ]] && fail "preset 0x99 is not offered by this headset" false
    echo "$2" > "$state/preset" ;;
  set)
    ((json)) && fail "--json is supported for status and anc" false
    shift
    for pair in "$@"; do
      name=${pair%%=*}; db=${pair#*=}
      grep -q "^$name=" "$state/bands" || fail "unknown slot '$name'" false
      sed -i "s/^$name=.*/$name=$db/" "$state/bands"
    done
    echo custom > "$state/preset" ;;
  *) fail "unsupported in the fake: ${1:-}" false ;;
esac
