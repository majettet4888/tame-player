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
xdotool key m; sleep 1; shot 2-menu-top
for k in 1 2 3 4 5; do xdotool key Down; sleep .3; done; shot 3-menu-premium; xdotool key Return; shot 4-premium
xdotool key m; sleep .8; xdotool key Down; sleep .3; xdotool key Down; sleep .3; xdotool key Return; sleep .8; for k in 1 2 3; do xdotool key Down; sleep .3; done; shot 5-settings
xdotool key Return; sleep .5; for k in 1 2 3 4 5; do xdotool key Down; sleep .3; done; xdotool key Return; shot 6-bronze
pkill tame_player; sleep 1
