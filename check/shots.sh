set -x
S=$1
cd "$GITHUB_WORKSPACE"; mkdir -p /tmp/intro
APP=./build/linux/x64/profile/bundle/tame_player
place(){ W=$(xdotool search --onlyvisible --class tame | tail -1); xdotool windowmove $W 0 0; xdotool windowsize $W 1920 1080; sleep $1; xdotool windowmove $W 0 0; xdotool windowfocus $W; sleep 1; }
shot(){ sleep ${2:-1.5}; import -window root -crop 1920x1080+1+20 +repage /tmp/shots/$1.png; }
k(){ local x; for x in "$@"; do xdotool key $x; sleep .35; done; }
n(){ local x; for x in $(seq $1); do xdotool key $2; sleep .22; done; }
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
hold Right; shot 02-hold-right; k BackSpace
wheel Right 12; shot 03-wheel-right; k BackSpace
k Right Right Right; shot 04-taps-right
k Escape; k Escape; shot 05-toast .4; k Escape; shot 06-exit 1; k Escape
# flipping fast in full screen: 60 presses, then one at a time
k Return; sleep 1; for x in $(seq 60); do xdotool key Down; sleep .06; done; shot 07-flip 3; for x in $(seq 14); do xdotool key Up; sleep .5; done; shot 08-flip2 3; pgrep tame_player >> /tmp/shots/alive.log || echo DEAD-after-flip >> /tmp/shots/alive.log
(date; pactl info | head -20; timeout 4 pactl list short sink-inputs; grep -E 'VmRSS|Threads' /proc/$(pgrep -x tame_player | head -1)/status) >> /tmp/shots/alive.log 2>&1
k Right; shot 09-info 1.5
k Left; shot 10-shelf 2; k Down; shot 12-shelf-fav 2; k Down; k Right; k Return; shot 15-picked 2; k Escape; shot 18-guide 1
n 6 Down; shot 18b-scrolled 1; k Escape; shot 18c-my-channel 1
# the side menu: scrolling fast, around the end
menu; (xdotool key --repeat 60 --delay 45 Down &); sleep .4; for i in $(seq -w 1 24); do import -window root -crop 760x1080+1+20 +repage -resize 380x /tmp/intro/m$i.png; done; montage /tmp/intro/m*.png -tile 8x -geometry +3+3 /tmp/shots/19-side-fast.png; sleep 2; shot 19b-side 1; k Escape; shot 19c-back 1
# search
k s; shot 1a-ask 1; k Down Return; sleep 1; xdotool type --delay 60 'w r a l'; shot 1b-wral 1; k Return; shot 1c-wral-full 4; k Escape; shot 1d-wral-guide 1
k s; k Down Return; sleep 1; xdotool type --delay 60 'a and e'; shot 1e-ae 1; k Escape; k s; k Down Return; sleep 1; xdotool type --delay 60 'hbo two'; shot 1f-hbo 1; k Escape; k s; k Down Return; sleep 1; xdotool type --delay 60 'music'; k Return; shot 1g-list 1; k Down Down Return; shot 1h-picked 4; k Escape
# settings
hold Right; k Return; sleep .4; shot 20-settings; k Down; k Return; shot 20b-pick; k Escape; k Down; k Return; shot 21-fav-groups; n 1 Down; k Return; shot 22-many; k Down Down Return; shot 23-many-on .5; k Escape Escape; k Down; k Return; shot 24-order; k Down; k Return; k Down Down; k Return; shot 24b-order .5; k Escape
n 4 Up; shot 24c-end; k Return; shot 24d-advanced; n 5 Down; shot 24e-adv2; k Escape; n 5 Up; shot 24f; k Return; shot 24g-backup 1; k Down; k Return; shot 24h-restore 1; k Escape; k Escape; sleep .5; shot 24i-menu; k Return; sleep .4; k Up Up; k Return; shot 24j-crash 1; k Escape; k Escape; k Down Down; k Return; hold Right; shot 25-remote; k Left; shot 26-left 1; k Escape; k Up; k Return; shot 26b-search 1; k Escape; shot 26c-back 1; k Escape
menu; shot 27-menu; k Down; k Return; sleep 1; hold Return; shot 28-fav-bar; k Escape; shot 28b-favs
hold Return; shot 29-options; k BackSpace; sleep .5
# multiview
n 40 Page_Up; k Return; sleep 2; hold Return; k Left Left; shot 60-bar 1; n 7 Left; for x in 1 2 3 4 5 6 7 8; do :; done; k BackSpace; sleep .5
snd(){ (echo "== $1"; pactl list sink-inputs | grep -E "Sink Input|Mute|media.name") >> /tmp/shots/sound.log; }
k Return; sleep .5; hold Return; k Down Down Down; shot 60b-options 1; k Return; shot 61-multi 3; snd one
k Return; shot 62-two 5; snd two-new-on; k Right; k Left; sleep .5; snd moved-left; shot 63-left 1; k Return; shot 64-menu 1; k Return; sleep 1; k Left; shot 64b-groups 1; k Down Down; k Return; shot 64c-group 1; k Down; k Return; shot 65-three 6; snd three
k Return Return; sleep 1; k Left; k Up; k Return; shot 65b-ask 1; k Down Return; sleep 1; xdotool type --delay 60 'music 1'; shot 65c-typed 1; k Return; shot 65d-list 1; k Down; k Return; shot 66-four 7; snd four
k Return Right Right Return; shot 67-bigger 2; k Return Right Right Right Return; shot 68-full 2; k Escape; shot 69-back 1
for c in $(seq 12); do k Return Right Return; sleep .6; k Left; n $(( c % 4 )) Down; k Return; sleep .5; n $c Down; k Return; sleep 3; done; shot 69b-changed 3
pgrep tame_player >> /tmp/shots/alive.log || echo DEAD-after-change >> /tmp/shots/alive.log
k Escape; shot 6a-leave 1; k Right Return; shot 6b-left 5; snd left
(date; pactl info | head -3; grep -E 'VmRSS|Threads' /proc/$(pgrep -x tame_player | head -1)/status) >> /tmp/shots/alive.log 2>&1
pkill tame_player; pulseaudio -k; sleep 1; pulseaudio --start --exit-idle-time=-1; pactl load-module module-null-sink sink_name=n; pactl set-default-sink n; $APP >> /tmp/shots/app-$S.log 2>&1 &
sleep 16; place 1
# movies, shows, apps
menu; n 3 Up; k Return; shot 30-movies 6; k Right Right; shot 31-movies-right 2; k Up; k Left; k Return; shot 33-drop 1; k Escape; k Right; k Return; sleep .5; xdotool type --delay 90 harbor; shot 34-search 2; k Down; shot 35-results 1; k Return; shot 36-detail 3; k Return; sleep 5; k Down; shot 37-movie 1.5; n 5 Right; shot 38-skip .3; sleep 3; k Escape
pkill tame_player; sleep 1; $APP >> /tmp/shots/app-$S.log 2>&1 & 
sleep 14; place 1; menu; n 2 Up; k Return; shot 40-shows 6; k Return; shot 41-show 3; k Down; k Down; shot 42-episodes 1; k Return; sleep 5; n 17 Right; shot 43-episode 5; shot 44-next 7; shot 45-after 9; k Escape; sleep 1; k Escape; k Escape; k Escape; k Escape; sleep 1
pkill tame_player; sleep 1; $APP >> /tmp/shots/app-$S.log 2>&1 &
sleep 14; place 1; menu; k Up; k Return; shot 50-apps 2; k Right; shot 51-apps2 1
grep 'tame: hear' /tmp/shots/app-$S.log > /tmp/shots/hear.log; grep -n -i -A8 "exception\|RenderFlex\|overflowed" /tmp/shots/app-$S.log | head -80 > /tmp/shots/errors.log
pkill tame_player; sleep 1

$APP >> /tmp/shots/app-$S.log 2>&1 &
sleep 14; place 1; shot 80-line 1; hold Right; k Return; sleep .6; k Up Up; k Return; shot 24j-crash 1; k Escape Escape Escape; sleep .5
for i in $(seq -w 1 10); do hold Right; k Return; sleep .3; k Down Return; sleep .3; k Down Return; sleep .3; [ $i = 04 ] && shot 7$i-panel .5; k Escape Escape Escape; sleep .5; shot 7$i 1; done
pkill tame_player
