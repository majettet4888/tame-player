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

$APP > /tmp/shots/app-$S.log 2>&1 &
sleep 14; place 3
wheel(){ xdotool key --repeat $2 --delay 70 $1; sleep .8; }
shot 01-guide
# hold Right: the usual way, then the way a wheel sends it, then plain taps
hold Right; shot 02-hold-right; k BackSpace
wheel Right 12; shot 03-wheel-right; k BackSpace
k Right Right Right; shot 04-taps-right
# held Back from later shows: full screen
xdotool keydown Escape; sleep 1.2; xdotool keyup Escape; shot 05-hold-back 1; k Escape
n 3 Down; shot 06-row3 .5; k Escape; shot 07-back-full 1; k Escape; shot 08-same-row 1
# shelf
n 3 Up; k Down; k Return; sleep 2; k Down; k Return; sleep 3; k Return; shot 09-info 1
k Left; shot 10-shelf 2; k Right Right Right; shot 11-shelf-right 1; k Down; shot 12-shelf-fav 2; k Down; shot 13-shelf-group 2; k Right Right; shot 14-group-right 1; k Return; shot 15-picked 2; k Right; shot 16-last 2; k Left; k Escape; shot 17-shelf-closed 6; k Escape; shot 18-guide 1
# settings
hold Right; k Return; sleep .4; shot 20-settings; n 5 Down; k Return; shot 21-fav-groups; n 3 Down; k Return; shot 22-xmas; k Down Down Return; shot 23-xmas-on 1; k Escape; shot 24-fav-groups2 1; k Escape; n 2 Down; k Return; shot 25-remote; k Left; shot 26-left 1; hold Right; shot 27-right-held 1; k Escape; k Escape
hold Right; k Return; sleep .4; k Return; shot 28-pick; k Escape; k Escape; sleep .5
hold Return; shot 29-options; k BackSpace; sleep .5
# movies, shows, apps
menu; n 3 Up; k Return; shot 30-movies 6; k Right Right; shot 31-movies-right 2; k Down; shot 32-row2 3; k BackSpace BackSpace; k Return; shot 33-drop 1; k Escape; k Right; k Return; xdotool type --delay 90 harbor; shot 34-search 2; k Down; shot 35-results 1; k Return; shot 36-detail 3; k Return; sleep 5; k Up; shot 37-movie 1; k space; shot 38-movie-paused 1; k Escape; sleep 1; n 5 Escape; sleep 1
shot 39-where; 
pkill tame_player; sleep 1; $APP >> /tmp/shots/app-$S.log 2>&1 & 
sleep 14; place 1; menu; n 2 Up; k Return; shot 40-shows 6; k Return; shot 41-show 3; k Down; k Down; shot 42-episodes 1; k Return; sleep 5; k Up; shot 43-episode 1; k Escape; sleep 1; k Escape; k Escape; k Escape; k Escape; sleep 1
pkill tame_player; sleep 1; $APP >> /tmp/shots/app-$S.log 2>&1 &
sleep 14; place 1; menu; k Up; k Return; shot 50-apps 2; k Right; shot 51-apps2 1
grep -n -i -A8 "exception\|RenderFlex\|overflowed" /tmp/shots/app-$S.log | head -80 > /tmp/shots/errors.log
pkill tame_player; sleep 1
