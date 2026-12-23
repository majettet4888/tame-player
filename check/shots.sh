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
xdotool key m; sleep .8; for k in 1 2 3 4; do xdotool key Down; sleep .4; done; xdotool key Return; sleep .8; xdotool key Down; sleep .3; xdotool key Down; shot 1-demo-row3
xdotool key m; sleep 1.2; xdotool key Down; sleep .09; import -window root -crop 1920x1080+1+20 +repage /tmp/shots/$S-2-dot-instant.png; shot 3-premium
xdotool key Down; sleep .3; xdotool key Down; shot 4-on-settings
xdotool key Return; shot 5-settings-open
xdotool key Escape; shot 6-closed
pkill tame_player; sleep 1
