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
sleep 1.2; for i in $(seq -w 1 26); do import -window root -resize 640x /tmp/intro/$i.png; sleep .12; done
montage /tmp/intro/*.png -tile 5x -geometry +3+3 /tmp/shots/00-intro.png; pkill tame_player; sleep 1
$APP > /tmp/shots/app-$S.log 2>&1 &
sleep 14; place 3
# side panel and guide
menu; shot 01-side-panel; n 4 Down; shot 02-side-us; k Return; shot 03-us-guide 3
n 4 Down; shot 04-no-listings; n 4 Up; k Return; shot 05-fullscreen 3; k BackSpace; sleep 1
menu; k Down; k Return; shot 06-nhl
hold Right; shot 07-hold-right; k Return; sleep .5; shot 08-settings; k BackSpace; k BackSpace; sleep .5
menu; k Up; k Return; sleep .5; k Right Right; shot 09-later; hold Return; shot 10-options-bar; k BackSpace; sleep .5; k BackSpace; sleep .5
# reminder is due about a minute after start
for i in $(seq 40); do sleep 1; done; shot 11-reminder; k BackSpace; sleep .5
k f; shot 12-bubble .6; k f; sleep 3
k s; sleep .8; xdotool type --delay 90 champs; shot 13-guide-search; k Escape; sleep .5
# movies
menu; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do :; done; n 7 Up; k Return; shot 20-movies 6
k Down; k Right Right; shot 21-movies-row2 2; k BackSpace; shot 22-top; k Return; shot 23-drop; n 3 Down; k Return; shot 24-newrel 3; n 2 Down; shot 25-newrel-down
k BackSpace; k Right; k Return; sleep .8; xdotool type --delay 90 harbor; shot 26-search 2; k Down; sleep .5; k Right; shot 27-results; k Return; shot 28-movie 3
k Return; shot 29-movie-playing 8; k Right; sleep 2; k BackSpace; shot 30-resume 2; k Right Right; k Return; shot 31-mylist; k BackSpace; sleep .4; k BackSpace; sleep .5; k Left; k Return; k Home; n 3 Up; sleep .3; shot 32-drop-again; k BackSpace; sleep .4; k BackSpace; sleep 1.2
# shows
shot 33-back-guide; menu; n 6 Up; k Return; shot 40-shows 5; k BackSpace; k Return; shot 41-shows-drop; k Up; shot 42-shows-networks-row; k Return; shot 43-networks; n 3 Down; k Return; shot 44-network 3; k Return; shot 45-show 3; k Return; shot 46-episode 7; k BackSpace; sleep 1; k BackSpace; sleep .5; k BackSpace; sleep .4; k BackSpace; sleep 1
menu; n 5 Up; k Return; shot 50-apps; k Right Down; shot 51-apps2; k Return; shot 52-apps-missing; k BackSpace; sleep 1; shot 53-end 3
grep -n -i -A8 "exception\|error" /tmp/shots/app-$S.log | head -60
pkill tame_player; sleep 1
