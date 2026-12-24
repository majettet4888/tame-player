set -x
O=/tmp/shots; P=com.tameplayer.tame_player
k(){ for x in "$@"; do adb shell input keyevent $x; sleep .6; done; }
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
c(){ case $1 in KEY_RIGHT) echo 106;; KEY_BACK) echo 158;; KEY_ENTER) echo 28;; esac; }
ev(){ echo "{\"id\":1,\"command\":\"inject\",\"events\":[1,$(c $1),$2,0,0,0]}" >&7; }
hold(){ ev $1 1; sleep 1.4; ev $1 0; sleep .6; }
wheel(){ for x in $(seq 14); do ev $1 1; ev $1 0; echo '{"id":1,"command":"delay","duration":70}' >&7; done; sleep 1.6; }
k 20 19; k 19 20; k 20 19
hold KEY_RIGHT; s 3-hold-right; k 4; s 4-closed
wheel KEY_RIGHT; s 5-wheel-right; k 4
ev KEY_RIGHT 1; ev KEY_RIGHT 0; sleep .5; ev KEY_RIGHT 1; ev KEY_RIGHT 0; s 6-two-taps
hold KEY_BACK; s 7-hold-back 1; k 4; s 8-guide
hold KEY_ENTER; s 9-hold-ok; k 4
hold KEY_RIGHT; k 20 20; k 23; s 10-remote; hold KEY_RIGHT; s 11-remote-right 1; wheel KEY_RIGHT; s 12-remote-wheel 1; k 4; k 4; s 13-guide
# hold BACK in another app
adb shell settings put secure enabled_accessibility_services $P/$P.BackService; adb shell settings put secure accessibility_enabled 1; sleep 2
adb shell am start -a android.settings.SETTINGS; s 14-other-app 3
adb shell input keyevent 20; ev KEY_BACK 1; ev KEY_BACK 0; s 15-short-back 2; adb shell am start -a android.settings.SETTINGS; sleep 3
hold KEY_BACK; s 16-held-back 3
# flipping fast on Android: 80 quick presses, then 20 slower ones; does it stay up?
k 23 23; sleep 2; k 23; sleep 2; for x in $(seq 80); do echo '{"id":1,"command":"inject","events":[1,108,1,0,0,0,1,108,0,0,0,0]}' >&7; echo '{"id":1,"command":"delay","duration":90}' >&7; done; sleep 12; s 17-flip 3
for x in $(seq 20); do adb shell input keyevent 19; sleep .6; done; s 18-flip2 4; adb shell pidof $P >> $O/top.txt || echo DEAD >> $O/top.txt
# multiview
k 23; sleep 1; k 20 20 20 23; s 19-multi 3; k 23; s 20-two 6; k 22 23 23; sleep 1; k 22 22 23; s 21-three 8; k 4; s 22-leave 1; k 22 23; s 23-left 4; adb shell pidof $P >> $O/top.txt || echo DEAD >> $O/top.txt; adb shell dumpsys meminfo $P | head -40 > $O/mem.txt
kill $G; exec 7>&-
adb logcat -d | grep -iE "flutter|tame|AndroidRuntime" | tail -150 > $O/logcat.txt
