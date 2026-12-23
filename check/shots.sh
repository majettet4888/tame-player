set -x
S=$1
cd /tmp && mkdir -p logos shots
for n in 20 2 4 12 7; do convert -size 108x72 xc:'#1c5fa5' -fill white -gravity center -pointsize 44 -annotate 0 $n logos/$n.png; done
(cd logos && python3 -m http.server 8099 >/dev/null 2>&1 &)
cd "$GITHUB_WORKSPACE"
./build/linux/x64/profile/bundle/tame_player > /tmp/shots/app-$S.log 2>&1 &
T0=$(date +%s); sleep 22
W=$(xdotool search --onlyvisible --class tame | tail -1); [ -z "$W" ] && { xwininfo -root -tree; exit 1; }; xdotool windowmove $W 0 0; xdotool windowsize $W 1920 1080; sleep 6; xdotool windowmove $W 0 0; xdotool windowfocus $W; sleep 2
shot(){ sleep 1.5; import -window root -crop 1920x1080+1+20 +repage /tmp/shots/$S-$1.png; }
d(){ for k in $(seq $1); do xdotool key Down; sleep .25; done; }
xdotool key m; sleep .8; for k in 1 2 3 4 5; do xdotool key Up; sleep .3; done
xdotool key Return; sleep .8; shot 1-settings
xdotool key Up; sleep .5; xdotool key Return; sleep .8; shot 2-advanced
d 5; shot 3-advanced-2
for k in 1 2 3 4 5 6; do xdotool key Up; sleep .25; done; shot 4-clear
xdotool key Return; shot 5-sure; xdotool key Return; shot 6-kept
xdotool key Return; sleep .5; xdotool key Right; sleep .3; xdotool key Return; shot 7-cleared
xdotool key Escape; sleep .4; xdotool key Escape; sleep .4
while [ $(( $(date +%s) - T0 )) -lt 126 ]; do sleep 1; done; shot 8-remind
xdotool key Right; sleep .3; shot 9-snooze; xdotool key Return; sleep .3; shot 91-after
xdotool key Escape; sleep .3; xdotool key m; sleep .8; xdotool key Down; sleep .3; xdotool key Down; sleep .4; xdotool key Return; shot 92-guide
pkill tame_player; sleep 1
