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

for try in 1 2 3; do
$APP > /tmp/shots/app-$S-$try.log 2>&1 &
sleep 14; place 3
xdotool key Down; sleep .6; import -window root /tmp/f1.png; xdotool key Up; sleep .6; import -window root /tmp/f2.png
D=$(compare -metric AE /tmp/f1.png /tmp/f2.png null: 2>&1 | cut -d' ' -f1); echo "try $try changed $D" >> /tmp/shots/freeze.log
[ "${D%.*}" != 0 ] && break
sudo gdb -p $(pgrep -n tame_player) -batch -ex 'thread apply all bt 14' > /tmp/shots/stuck-$try.log 2>&1; pkill -9 tame_player; sleep 2
done
# reminder: due about 20 s after start, handled first
sleep 14; shot 11-reminder; k Right; shot 11b-snooze .5; k BackSpace; sleep .5
# movies
menu; n 3 Up; k Return; sleep 5; k BackSpace; k Right; k Return; sleep .8; xdotool type --delay 90 harbor; sleep 1; k Down; sleep .5; k Return; sleep 2; k Return; shot 29-movie-playing 2; k Right Right Right Right; shot 29b-movie 3; k BackSpace; shot 30-resume 2; k Return; shot 30b-resumed 3; k BackSpace; sleep 1; k BackSpace; k BackSpace; sleep .5; shot 32-continue; k BackSpace; sleep 1.2
# shows
shot 33-back-guide; menu; n 2 Up; k Return; shot 40-shows 5; k BackSpace; k Return; shot 41-shows-drop; k Up; shot 42-shows-networks-row; k Return; shot 43-networks; n 3 Down; k Return; shot 44-network 3; k Return; shot 45-show 3; k Return; shot 46-episode 5; k BackSpace; sleep 1; k BackSpace; sleep .5; k BackSpace; sleep .4; k BackSpace; sleep 1.2; shot 47-guide
# hold OK on a poster adds it to My List
k Return; shot 48-osd 2; k BackSpace; sleep .8
# ---- every setting. Settings: open, step to it, change it, look, change it back
opens(){ hold Right; k Return; sleep .4; }
opens; k Return; k Down; k Return; shot s01-text-xl; k Up; k Return; k BackSpace
k Down; k Return; k Down; k Return; shot s02-theme-next; k Up; k Return; k BackSpace
k Down; k Return; sleep .4; shot s03-groups; k Down Down; k Return; k BackSpace; shot s03b-one-hidden; k Return; sleep .3; k Return; k BackSpace
k Down; k Return; sleep .4; k Return; sleep .4; k Return; shot s04-fav-all; k Down; k Return; k BackSpace; k BackSpace
k Down; k Return; sleep .4; shot s05-hide; k BackSpace
k Down; k Return; shot s06-when-opens; k Return
k Down; k Return; sleep .3; shot s07-remind-me; k BackSpace; k Down; k Return; shot s08-upcoming; k BackSpace
k Down; k Return; sleep .6; xdotool type --delay 90 1234; k Return; shot s09-pin; k Escape; sleep .6
opens; k Up; sleep .4; shot s10-last; k Return; sleep .5
# advanced
k Return; k Down; k Return; shot a01-preview-zoom; k Down; k Return; shot a01b-preview-fit; k Up Up; k Return; k BackSpace
k Down; k Return; k Down Down Down; k Return; shot a02-full-stretch; k Up Up Up; k Return; k BackSpace
k Down; k Return; shot a03-tvcolor; k Return
k Down; k Return; k Down; k Return; k BackSpace; shot a04-audio-spanish
k Down; k Return; shot a05-subs; k Return
k Down; k Return; shot a06-order; k Return
k Down; k Return; k Up; k Return; shot a07-days; k Down; k Return; k BackSpace
k Down; k Return; shot a08-reload
k Down; k Right; shot a09-shift; k Left
k Down; k Return; k Down Down; k Return; sleep 4; shot a10-format; tail -3 /tmp/shots/server.log > /tmp/shots/format.log; k Up Up; k Return; k BackSpace; sleep 2
k Down; k Return; shot a11-nums; k Return
k Down; k Return; shot a12-logos; k Return
k Down; k Return; shot a13-times; k Return
k Down; k Return; shot a14-24h; k Return
k Down; k Return; shot a15-posters; k BackSpace
k Down; k Return; sleep .4; shot a16-intro; k BackSpace
k Down; k Return; shot a17-clear-recent
k Down; k Return; shot a18-clear-fav; k BackSpace; k BackSpace; k BackSpace; k BackSpace; sleep .5
# ---- side panel, every row that isn't a group
menu; for i in $(seq 16); do xdotool key Down; sleep .15; done; shot p1-bottom
grep -n -i -A8 "exception\|RenderFlex" /tmp/shots/app-$S-*.log | head -60 > /tmp/shots/errors.log
pkill tame_player; sleep 1
