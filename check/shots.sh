set -x
S=$1
cd "$GITHUB_WORKSPACE"; mkdir -p /tmp/intro
APP=./build/linux/x64/profile/bundle/tame_player
place(){ W=$(xdotool search --onlyvisible --class tame | tail -1); xdotool windowmove $W 0 0; xdotool windowsize $W 1920 1080; sleep $1; xdotool windowmove $W 0 0; xdotool windowfocus $W; sleep 1; }
shot(){ sleep ${2:-1.5}; import -window root -crop 1920x1080+1+20 +repage /tmp/shots/$1.png; }
k(){ for x in "$@"; do xdotool key $x; sleep .35; done; }
n(){ for x in $(seq $1); do xdotool key $2; sleep .22; done; }
hold(){ xdotool keydown $1; sleep 1; xdotool keyup $1; sleep .5; }
menu(){ xdotool key m; sleep .8; }
# the intro, frame by frame
$APP > /tmp/shots/app-intro.log 2>&1 & 
sleep 1.2; for i in $(seq -w 1 34); do import -window root -resize 640x /tmp/intro/$i.png; sleep .12; done
montage /tmp/intro/*.png -tile 5x -geometry +3+3 /tmp/shots/00-intro.png; pkill tame_player; sleep 1

for try in $(seq 1 12); do
$APP > /tmp/shots/app-$S-$try.log 2>&1 &
sleep 13; place 1
F=0; for c in 1 2 3; do import -window root /tmp/f1.png; xdotool key Down; sleep .7; import -window root /tmp/f2.png; D=$(compare -metric AE /tmp/f1.png /tmp/f2.png null: 2>&1 | cut -d' ' -f1); echo "try $try.$c changed $D" >> /tmp/shots/freeze.log; [ "${D%.*}" = 0 ] && F=1; sleep .5; done
[ $F = 1 ] && sudo gdb -p $(pgrep -n tame_player) -batch -ex 'thread apply all bt 16' > /tmp/shots/stuck-$try.log 2>&1
[ $try = 12 ] && [ $F = 0 ] && break
pkill -9 tame_player; sleep 1
done
k Up Up Up; shot 01-guide; menu; shot 02-panel; k BackSpace; sleep 12; shot 11-reminder; k BackSpace; sleep .5
menu; n 3 Up; k Return; sleep 5; k BackSpace; k Right; k Return; shot 26-search0; xdotool type --delay 90 harbor; shot 26-search 2; k Down; sleep .5; k Return; sleep 2; k Return; shot 29-movie 6; k BackSpace; sleep 1; k BackSpace; k Escape; sleep .5; k BackSpace; sleep 1
grep -n -i -A8 "exception\|RenderFlex" /tmp/shots/app-$S-*.log | head -60 > /tmp/shots/errors.log
pkill tame_player; sleep 1
