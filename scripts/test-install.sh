#!/bin/bash
# Checks scripts/install.sh with made-up apps in a temporary folder. The commands that would touch the
# Mac (open, pkill, pgrep, codesign) are stand-ins, and cp and mv fail when a check asks them to.
set -uo pipefail
cd "$(dirname "$0")/.."

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
export LOG="$WORK/log"
FAILS=0

stand_in() { printf '#!/bin/bash\n%s\n' "$2" > "$WORK/bin/$1"; chmod +x "$WORK/bin/$1"; }
mkdir "$WORK/bin"
stand_in open 'echo "open $1" >> "$LOG"'
stand_in pkill 'echo "pkill $2" >> "$LOG"'
stand_in pgrep 'exit 1'
stand_in codesign '[ "${BREAK:-}" != codesign ]'
# Runs out of space with half of the app copied.
stand_in cp 'if [ "${BREAK:-}" = cp ]; then mkdir "$3"; echo half > "$3/version"; echo "cp: No space left on device" >&2; exit 1; fi
PATH=${PATH#*:}; exec cp "$@"'
stand_in mv 'if [ "${BREAK:-}" = mv ] && [[ $1 == */new.app ]]; then echo "mv: Operation not permitted" >&2; exit 1; fi
PATH=${PATH#*:}; exec mv "$@"'

# Makes a new build and a folder to install it in, with the given version there already, if any.
prepare() {
  rm -rf "$WORK/build" "$WORK/Applications" "$LOG"
  mkdir -p "$WORK/build/Tomo.app" "$WORK/Applications"
  touch "$LOG"
  echo new > "$WORK/build/Tomo.app/version"
  if [ $# -gt 0 ]; then
    mkdir "$WORK/Applications/Tomo.app"
    echo "$1" > "$WORK/Applications/Tomo.app/version"
  fi
}

install() { PATH="$WORK/bin:$PATH" BREAK="${1:-}" bash scripts/install.sh "$WORK/build/Tomo.app" "$WORK/Applications" 2>/dev/null; }

# check <what should be true> <command...>
check() {
  local what=$1
  shift
  if "$@"; then
    echo "PASS $what"
  else
    echo "FAIL $what"
    FAILS=$((FAILS + 1))
  fi
}
# The folder holds this version of Tomo.app and no leftovers.
only_has() { [ "$(ls -A "$WORK/Applications")" = Tomo.app ] && [ "$(cat "$WORK/Applications/Tomo.app/version")" = "$1" ]; }
log_is() { [ "$(cat "$LOG")" = "$1" ]; }
OPENED="pkill Tomo
open $WORK/Applications/Tomo.app"

prepare
check "a first install works" install
check "  the app is there" only_has new
check "  and is opened" log_is "$OPENED"

prepare old
check "an update works" install
check "  the new app is there" only_has new
check "  and is opened after the old one is told to quit" log_is "$OPENED"

for step in cp codesign mv; do
  prepare old
  check "an update stops when $step fails" eval "! install $step"
  check "  the old app is still there" only_has old
  check "  and was not told to quit" log_is ""
done

echo "$FAILS failed"
[ "$FAILS" = 0 ]
