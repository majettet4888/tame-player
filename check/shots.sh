set -x
S=$1
cd /tmp && mkdir -p logos shots
for n in 20 2 4 12 7; do convert -size 108x72 xc:'#1c5fa5' -fill white -gravity center -pointsize 44 -annotate 0 $n logos/$n.png; done
(cd logos && python3 -m http.server 8099 >/dev/null 2>&1 &)
cd "$GITHUB_WORKSPACE"
./build/linux/x64/profile/bundle/tame_player > /tmp/shots/app-$S.log 2>&1 &
sleep 22
W=$(xdotool search --onlyvisible --class tame | tail -1); [ -z "$W" ] && { xwininfo -root -tree; exit 1; }; xdotool windowmove $W 0 0; xdotool windowsize $W 1920 1080; sleep 6; xdotool windowmove $W 0 0; xdotool windowfocus $W; sleep 2
shot(){ sleep 1.5; import -window root -crop 1920x1080+1+20 +repage /tmp/shots/$S-$1.png; }
shot 1-start
xdotool key Left; shot 2-left-no-catchup
xdotool key Escape; sleep 1; xdotool key Up; sleep .4; xdotool key Left; sleep .4; xdotool key Left; shot 3-past-catchup
xdotool key Down; shot 4-down-back-to-now
xdotool key Up; sleep .4; xdotool key Left; sleep .4; xdotool key Left; sleep .5; xdotool key Escape; shot 5-back-once-now
xdotool key m; sleep 1; xdotool key Down; sleep .3; xdotool key Down; sleep .3; xdotool key Down; shot 6-browse-catchup
xdotool key Down; sleep .3; xdotool key Down; shot 7-browse-premium; xdotool key Return; shot 8-premium-open
xdotool keydown Return; sleep 1.2; xdotool keyup Return; shot 9-options
pkill tame_player; sleep 1
