#!/bin/bash
# On-screen smoke test, written for the GitHub macOS runner. It starts the real app on the desktop,
# pokes it with synthetic mouse events, and checks what the app says happened. Time runs 60 times
# fast (--debug-fast), so a 25 minute focus round takes 25 seconds. Screenshots go to build/smoke.
#
# Run ./build.sh first. Exits with the number of failed checks.
set -uo pipefail
cd "$(dirname "$0")/.."

OUT="build/smoke"
STATE="$PWD/$OUT/state.json"
BIN="build/Tomo.app/Contents/MacOS/Tomo"
FAILS=0
rm -rf "$OUT"
mkdir -p "$OUT"

swiftc -O scripts/mouse.swift -o build/mouse || { echo "FAIL could not build the mouse helper"; exit 1; }

"$BIN" --debug-fresh --debug-fast --debug-state "$STATE" > "$OUT/app.log" 2>&1 &
APP_PID=$!
trap 'kill "$APP_PID" 2>/dev/null' EXIT

for _ in $(seq 1 40); do
  [ -s "$STATE" ] && break
  sleep 0.25
done
[ -s "$STATE" ] || { echo "FAIL the app never wrote its state file"; cat "$OUT/app.log"; exit 1; }
sleep 2.5

q() { jq -r "$1" "$STATE"; }

summary() { jq -c '{phase, running, round, secondsLeft, hovering, roundsToday, bannerTitle, widget}' "$STATE" 2>/dev/null; }

# check <what should be true> <jq filter>
check() {
  if jq -e "$2" "$STATE" > /dev/null 2>&1; then
    echo "PASS $1"
  else
    echo "FAIL $1 :: $(summary)"
    FAILS=$((FAILS + 1))
  fi
}

# wait_for <jq filter> <seconds>
wait_for() {
  local tries=$(( $2 * 4 ))
  for _ in $(seq 1 "$tries"); do
    jq -e "$1" "$STATE" > /dev/null 2>&1 && return 0
    sleep 0.25
  done
  return 1
}

# shot <name> [x y width height]   (clipped to the screen)
shot() {
  local name=$1
  if [ $# -eq 5 ]; then
    local x=$2 y=$3 w=$4 h=$5 sw sh
    sw=$(q '.screen.width | floor')
    sh=$(q '.screen.height | floor')
    [ "$x" -lt 0 ] && x=0
    [ "$y" -lt 0 ] && y=0
    [ $((x + w)) -gt "$sw" ] && w=$((sw - x))
    [ $((y + h)) -gt "$sh" ] && h=$((sh - y))
    screencapture -x -R"$x,$y,$w,$h" "$OUT/$name.png" || echo "WARN no screenshot for $name"
  else
    screencapture -x "$OUT/$name.png" || echo "WARN no screenshot for $name"
  fi
}

# A point inside the floating timer's window, given as an offset from its top left corner.
# The window is 108 x 144: a 14 pt clear margin around the 80 x 116 pill.
wx() { q ".widget.x + $1 | floor"; }
wy() { q ".widget.y + $1 | floor"; }
FACE_X=54; FACE_Y=50      # middle of the ring
TIME_Y=89                 # the countdown text
SKIP_X=71; ROW_Y=111      # the skip button in the hover row

widget_shot() { shot "$1" $(( $(wx 0) - 40 )) $(( $(wy 0) - 30 )) 190 205; }
banner_shot() { shot "$1" $(( $(q '.screen.width / 2 | floor') - 220 )) 0 440 150; }

echo "== launch =="
sw_vers -productVersion
echo "screen: $(q '.screen | "\(.width) x \(.height)"')"
check "starts ready, in focus, at 25:00" '.phase == "focus" and .running == false and .secondsLeft == 1500'
check "the floating timer is on screen" '.widgetVisible == true'
check "the menu bar item has a place" '.statusItem.width > 0'
check "the welcome banner showed" '.bannerTitle | startswith("Hi")'
shot 01-desktop
widget_shot 02-ready
banner_shot 03-welcome

echo "== hover =="
build/mouse move "$(wx $FACE_X)" "$(wy $FACE_Y)"
sleep 0.8
check "hovering is noticed" '.hovering == true'
widget_shot 04-hover

echo "== click to start =="
build/mouse click "$(wx $FACE_X)" "$(wy $FACE_Y)"
sleep 0.7
check "a click starts the focus round" '.running == true and .phase == "focus"'

echo "== skip =="
build/mouse click "$(wx $SKIP_X)" "$(wy $ROW_Y)"
sleep 0.7
check "skip goes straight to a running rest" '.phase == "rest" and .running == true'
check "a skipped round is not counted" '.roundsToday == 0'
widget_shot 05-rest

echo "== the rest runs out =="
wait_for '.phase == "focus" and .round == 2' 12
check "the rest ends into round 2, already running" '.phase == "focus" and .round == 2 and .running == true'
check "the banner says back to focus" '.bannerTitle | startswith("Back to focus")'
sleep 0.7
banner_shot 06-banner-focus

echo "== pause =="
build/mouse click "$(wx $FACE_X)" "$(wy $FACE_Y)"
sleep 0.7
check "a click pauses" '.running == false and .phase == "focus"'
build/mouse move 300 500
sleep 0.8
check "hovering ends when the mouse leaves" '.hovering == false'
widget_shot 07-paused

echo "== drag =="
X0=$(wx 0)
Y0=$(wy 0)
build/mouse drag "$(wx $FACE_X)" "$(wy $TIME_Y)" "$(( $(wx $FACE_X) - 300 ))" "$(( $(wy $TIME_Y) + 120 ))"
sleep 0.9
check "dragging moves the timer" \
  ".widget.x > $((X0 - 304)) and .widget.x < $((X0 - 296)) and .widget.y > $((Y0 + 116)) and .widget.y < $((Y0 + 124))"
check "a drag is not a click" '.running == false'
widget_shot 08-dragged

echo "== menus =="
SX=$(q '.statusItem.x + .statusItem.width / 2 | floor')
SY=$(q '.statusItem.y + .statusItem.height / 2 | floor')
build/mouse click "$SX" "$SY"
sleep 1.3
shot 09-status-menu $((SX - 340)) 0 440 440
build/mouse key 53
sleep 0.7
build/mouse rightclick "$(wx $FACE_X)" "$(wy $FACE_Y)"
sleep 1.3
shot 10-context-menu $(( $(wx 0) - 60 )) $(( $(wy 0) - 40 )) 460 470
build/mouse key 53
sleep 0.7
check "the menus changed nothing" '.running == false and .phase == "focus" and .round == 2'

# Open the menu bar menu, walk down it with the arrow keys, optionally press more keys, then Return.
# menu_pick <times to press Down> [more key codes...]     125 is Down, 124 is Right, 36 is Return.
menu_pick() {
  build/mouse click "$SX" "$SY"
  sleep 1
  for _ in $(seq 1 "$1"); do
    build/mouse key 125
    sleep 0.12
  done
  shift
  for code in "$@"; do
    build/mouse key "$code"
    sleep 0.3
  done
  build/mouse key 36
  sleep 0.9
}

echo "== menu items do their job =="
# Counting only items that can be chosen: Resume, Skip, Restart, Start Over, Rhythm, Floating Timer.
menu_pick 6
check "the menu hides the floating timer" '.widgetVisible == false'
shot 10b-menu-bar-only $((SX - 340)) 0 440 120
menu_pick 6
check "and the menu brings it back" '.widgetVisible == true'

echo "== the focus round runs out =="
build/mouse click "$(wx $FACE_X)" "$(wy $FACE_Y)"
sleep 0.6
check "a click resumes" '.running == true and .phase == "focus"'
wait_for '.phase == "rest"' 32
check "focus ends into a running rest" '.phase == "rest" and .running == true'
check "the finished round is counted" '.roundsToday == 1'
check "the banner says rest time" '.bannerTitle | startswith("Rest time")'
sleep 0.7
banner_shot 11-banner-rest
build/mouse move 300 500
sleep 0.5
widget_shot 12-resting
shot 13-desktop-end

echo "== changing the rhythm from the menu =="
# Rhythm is the fifth item. Right opens its submenu on Classic, Down moves to Long focus.
menu_pick 5 124 125
check "the menu switches to 52 / 17" \
  '.rhythm == "long-focus" and .secondsLeft == 3120 and .running == false and .round == 1'
widget_shot 13b-long-focus
# 52 / 17 has no long rest, so there is no Start Over item and Rhythm is now the fourth.
menu_pick 4 124
check "and back to classic" '.rhythm == "classic" and .secondsLeft == 1500 and .running == false'

# The two dialogs. Each gets its own launch, opened by a debug flag, because picking an item out of
# a submenu by coordinates would be fragile.
relaunch() {
  kill "$APP_PID" 2>/dev/null
  wait "$APP_PID" 2>/dev/null
  rm -f "$STATE"
  "$BIN" --debug-fresh --debug-state "$STATE" "$@" > "$OUT/$LOG" 2>&1 &
  APP_PID=$!
  wait_for '.dialog.width > 0' 10
  sleep 0.6
}
dialog_shot() {
  shot "$1" $(( $(q '.dialog.x | floor') - 24 )) $(( $(q '.dialog.y | floor') - 24 )) \
    $(( $(q '.dialog.width | floor') + 48 )) $(( $(q '.dialog.height | floor') + 48 ))
}
# Click the dialog's icon so it has the keyboard, then press Return for its default button.
dialog_confirm() {
  build/mouse click "$(q '.dialog.x + .dialog.width / 2 | floor')" "$(q '.dialog.y + 44 | floor')"
  sleep 0.4
  build/mouse key 36
  sleep 0.9
}

echo "== why these times =="
LOG=why.log relaunch --debug-show why
check "the explanation opens" '.dialog.width > 0'
dialog_shot 14-why
dialog_confirm

echo "== custom times =="
LOG=custom.log relaunch --debug-show custom --debug-login-item
check "the custom times form opens" '.dialog.width > 0'
dialog_shot 15-custom
dialog_confirm
wait_for '.rhythm == "custom"' 4
check "confirming it applies the custom rhythm" '.rhythm == "custom" and .secondsLeft == 1800 and .running == false'
widget_shot 16-custom-applied

echo "== open at login (for information) =="
cat "$OUT/custom.log"
echo "== app log =="
tail -n 20 "$OUT/app.log"
echo "== $FAILS failed =="
exit "$FAILS"
