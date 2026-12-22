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
for k in 1 2 3; do xdotool key Down; sleep .3; done; shot 2-down3
xdotool key Up; sleep .3; xdotool key Up; shot 3-up
xdotool key Down Down Down Down Down Down; shot 4-bottom
xdotool key Up Up; xdotool key Right; shot 5-right
xdotool key Right; sleep .2; xdotool key Right; sleep .2; xdotool key Right; shot 6-right-more
xdotool key m; shot 7-menu
xdotool key Escape; sleep 1; xdotool key s; shot 8-search
xdotool key Escape; sleep 1; xdotool keydown Return; sleep 1.2; xdotool keyup Return; shot 9-options
xdotool key Escape; sleep 1; xdotool key f; sleep .6; shot 10-unfav; sleep 3; xdotool key f; shot 11-fav; sleep 4; pkill tame_player; sleep 1
