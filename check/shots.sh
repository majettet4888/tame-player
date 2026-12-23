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
d(){ for k in $(seq $1); do xdotool key Down; sleep .25; done; }
xdotool key m; sleep .8; xdotool key Up; sleep .3; xdotool key Up; sleep .3; xdotool key Up;sleep .3; xdotool key Up; sleep .3; xdotool key Up; sleep .3; shot 0-menu
xdotool key Return; sleep .8; shot 1-settings
xdotool key Up; sleep .5; shot 2-bottom
xdotool key Return; sleep .8; shot 3-advanced
xdotool key Return; sleep .8; xdotool key Down; sleep .3; xdotool key Return; shot 4-preview-zoom
xdotool key Escape; sleep .5; d 1; xdotool key Return; sleep .8; shot 5-full-picture
xdotool key Escape; sleep .5; d 9; shot 6-order
xdotool key Return; shot 7-az
xdotool key Escape; sleep .5; shot 8-back-main
xdotool key Escape; shot 9-guide
pkill tame_player; sleep 1
