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
ev(){ adb emu event send EV_KEY:$1:$2 EV_SYN:0:0 > /dev/null; }
hold(){ ev $1 1; sleep 1.4; ev $1 0; sleep .6; }
wheel(){ for x in $(seq 14); do ev $1 1; ev $1 0; done; sleep .6; }
k 20 19; k 19 20; k 20 19
hold KEY_RIGHT; s 3-hold-right; k 4; s 4-closed
wheel KEY_RIGHT; s 5-wheel-right; k 4
ev KEY_RIGHT 1; ev KEY_RIGHT 0; sleep .5; ev KEY_RIGHT 1; ev KEY_RIGHT 0; s 6-two-taps
hold KEY_BACK; s 7-hold-back 1; k 4; s 8-guide
hold KEY_ENTER; s 9-hold-ok; k 4
hold KEY_RIGHT; k 20 20; k 23; s 10-remote; hold KEY_RIGHT; s 11-remote-right 1; wheel KEY_RIGHT; s 12-remote-wheel 1; k 4; k 4; s 13-guide
kill %1
adb logcat -d | grep -iE "flutter|tame|AndroidRuntime" | tail -150 > $O/logcat.txt
