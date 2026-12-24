set -x
O=/tmp/shots; P=com.tameplayer.tame_player
k(){ local x; for x in "$@"; do adb shell input keyevent $x; sleep .6; done; }
s(){ sleep ${2:-2}; adb exec-out screencap -p > $O/e-$1.png; adb shell dumpsys activity activities | grep -m1 -E "topResumedActivity|mResumedActivity" | sed "s/^/$1 /" >> $O/top.txt; }
adb shell settings put system accelerometer_rotation 0; adb shell wm size 1920x1080; adb shell wm density 240
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -n $P/.MainActivity
s 1-intro 5; sleep 18; s 2-guide
adb shell getevent -lt > $O/inputs.txt &
G=$!
# a pretend remote plugged into the device
mkfifo /tmp/rc; (adb shell uinput - < /tmp/rc > $O/uinput.txt 2>&1 &); exec 7> /tmp/rc
echo '{"id":1,"command":"register","name":"Test Remote","vid":6421,"pid":9999,"bus":"usb","configuration":[{"type":100,"data":[1]},{"type":101,"data":[28,103,105,106,108,158]}]}' >&7; sleep 3
c(){ case $1 in KEY_RIGHT) echo 106;; KEY_BACK) echo 158;; KEY_ENTER) echo 28;; KEY_DOWN) echo 108;; KEY_UP) echo 103;; esac; }
ev(){ echo "{\"id\":1,\"command\":\"inject\",\"events\":[1,$(c $1),$2,0,0,0]}" >&7; }
hold(){ ev $1 1; sleep 1.4; ev $1 0; sleep .6; }
wheel(){ for x in $(seq 14); do ev $1 1; ev $1 0; echo '{"id":1,"command":"delay","duration":70}' >&7; done; sleep 1.6; }
k 20 19; k 19 20; k 20 19
hold KEY_RIGHT; s 3-hold-right; k 4; s 4-closed
wheel KEY_RIGHT; s 5-wheel-right; k 4
ev KEY_RIGHT 1; ev KEY_RIGHT 0; sleep .5; ev KEY_RIGHT 1; ev KEY_RIGHT 0; s 6-two-taps
# a thumb that slides onto Down in the middle of a long press, two ways; then uneven gaps
ev KEY_RIGHT 1; sleep .25; ev KEY_DOWN 1; sleep .1; ev KEY_RIGHT 0; sleep .6; ev KEY_DOWN 0; s 6b-slip-over; k 4
ev KEY_RIGHT 1; sleep .3; ev KEY_RIGHT 0; ev KEY_DOWN 1; sleep .6; ev KEY_DOWN 0; s 6c-slip-roll; k 4
for x in 60 110 70 120 80 130 60 110 70 120; do ev KEY_RIGHT 1; ev KEY_RIGHT 0; echo "{\"id\":1,\"command\":\"delay\",\"duration\":$x}" >&7; done; sleep 1; s 6d-uneven; k 4
ev KEY_RIGHT 1; ev KEY_RIGHT 0; sleep .4; ev KEY_DOWN 1; ev KEY_DOWN 0; s 6e-right-down
ev KEY_BACK 1; sleep .7; ev KEY_BACK 0; s 6f-slow-back 1; sleep 3; ev KEY_BACK 1; sleep 1.7; ev KEY_BACK 0; s 7-hold-back 1; k 4; s 8-guide
hold KEY_ENTER; s 9-hold-ok; k 4
hold KEY_RIGHT; k 20 20; k 23; s 10-remote; hold KEY_RIGHT; s 11-remote-right 1; wheel KEY_RIGHT; s 12-remote-wheel 1; k 4; k 4; s 13-guide
# hold BACK in another app
adb shell settings put secure enabled_accessibility_services $P/$P.BackService; adb shell settings put secure accessibility_enabled 1; sleep 2
k 3; sleep 3; adb shell am start -a android.settings.SOUND_SETTINGS; s 14-other-app 5
ev KEY_BACK 1; ev KEY_BACK 0; s 15-short-back 3; adb shell am start -a android.settings.SOUND_SETTINGS; sleep 4
hold KEY_BACK; s 16-held-back 4
again(){ adb shell am force-stop $P; sleep 1; adb shell am start -n $P/.MainActivity; sleep ${1:-24}; }
bad(){ adb logcat -d | grep -cE "ANR in $P|Fatal signal.*tame|FATAL EXCEPTION"; }
# starting up over and over: does it ever freeze or close?
for i in $(seq 14); do again 13; k 20 19; sleep 3; [ $((i%2)) = 0 ] && { adb shell am force-stop $P; sleep 1; adb shell am start -n $P/.MainActivity; sleep $((6+i/2)); hold KEY_RIGHT; sleep 1; adb exec-out screencap -p | convert - -resize 480x $O/hr-$(printf %02d $i).png; k 4; sleep 4; }; adb exec-out screencap -p | convert - -resize 480x $O/st-$(printf %02d $i).png; echo "start $i pid=$(adb shell pidof $P) bad=$(bad)" >> $O/starts.txt; done; s 17a-start 1
# movies, opened and closed over and over
again; k 82; sleep 1; k 19 19 19 23; sleep 9; k 23; sleep 4; k 23; sleep 10; k 20; s 24-movie 1; s 25-captions 5; k 22 22 22 22 22; s 26-skip 5; k 4; sleep 2
for i in 1 2 3 4 5; do k 23; sleep 7; [ $i = 5 ] && s 27-again 1; k 4; sleep 2; done; echo "movies pid=$(adb shell pidof $P) bad=$(bad)" >> $O/starts.txt
# flipping fast on Android: 80 quick presses, then slower ones at the pace of a person
again; k 23; sleep 8; for x in $(seq 80); do echo '{"id":1,"command":"inject","events":[1,108,1,0,0,0,1,108,0,0,0,0]}' >&7; echo '{"id":1,"command":"delay","duration":90}' >&7; done; sleep 14; s 17-flip 3
for x in $(seq 20); do adb shell input keyevent 19; sleep .6; done; for x in $(seq 12); do adb shell input keyevent 20; sleep 1.6; done; s 18-flip2 5; echo "flips pid=$(adb shell pidof $P) bad=$(bad)" >> $O/starts.txt
# multiview, in and out several times
again; for i in 1 2 3; do k 23; sleep 1; k 23; sleep 1; k 20 20 20 23; s 19-multi 3; k 23; s 20-two-$i 8; k 23 23; sleep 1; k 21 20 23; sleep .5; k 20 23; s 21-three-$i 9; k 23 22 22 23; s 21b-bigger 3; k 4; s 22-leave 1; k 22 23; s 23-left-$i 7; k 4; sleep 1; k 23; sleep 2; k 4; sleep 3; done; echo "multi pid=$(adb shell pidof $P) bad=$(bad)" >> $O/starts.txt
# changing channels in multiview, over and over, small and big
again; k 23; sleep 1; k 23; sleep 1; k 20 20 20 23; sleep 3; k 23; sleep 8; s 30-change-0 1
for c in $(seq 24); do k 23 22 23; sleep .5; k 21 23; sleep .5; for y in $(seq $((c%9))); do adb shell input keyevent 20; done; k 23; sleep $((2+c%4)); [ $((c%5)) = 0 ] && k 22; [ $((c%6)) = 0 ] && { s 30-change-$c 1; k 23 22 22 23; }; echo "change $c pid=$(adb shell pidof $P) bad=$(bad)" >> $O/starts.txt; done
adb shell dumpsys media.audio_flinger | grep -E "Tracks|active|tame" | head -20 > $O/audio.txt; s 31-changed 3; k 4 22 23; s 32-left 6
adb shell dumpsys dropbox --print data_app_anr | head -400 > $O/anr.txt; adb shell dumpsys dropbox --print data_app_native_crash | head -300 > $O/crash.txt
kill $G; exec 7>&-
adb logcat -d | grep -iE "flutter|tame|AndroidRuntime|ANR|DEBUG" | tail -400 > $O/logcat.txt
