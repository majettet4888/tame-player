set -x
O=/tmp/shots; P=com.tameplayer.tame_player
k(){ for x in "$@"; do adb shell input keyevent $x; sleep .6; done; }
s(){ sleep ${2:-2}; adb exec-out screencap -p > $O/e-$1.png; adb shell dumpsys activity activities | grep -m1 -E "topResumedActivity|mResumedActivity" | sed "s/^/$1 /" >> $O/top.txt; }
adb shell settings put system accelerometer_rotation 0; adb shell wm size 1920x1080; adb shell wm density 240
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -n $P/.MainActivity
s 1-intro 5; sleep 18; s 2-guide
adb root; sleep 3; adb shell getevent -pl > $O/inputs.txt
# a real keyboard device that has KEY_RIGHT
D=$(adb shell getevent -pl | awk '/^add device/{d=$4} /KEY_RIGHT /||/KEY_RIGHT$/{print d; exit}' | tr -d '\r'); echo "device $D" >> $O/top.txt
ev(){ echo "sendevent $D 1 $1 $2; sendevent $D 0 0 0;"; }
hold(){ adb shell "$(ev $1 1) sleep 1.3; $(ev $1 0)"; sleep .6; }
wheel(){ adb shell "for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14; do $(ev $1 1) $(ev $1 0) sleep 0.07; done"; sleep .6; }
k 20 19
hold 106; s 3-hold-right; k 4; s 3b-closed
wheel 106; s 4-wheel-right; k 4
k 22; k 22; k 22; s 5-later; hold 158; s 6-hold-back 1; k 4; s 7-guide
k 20; k 20; k 4; s 8-tap-back 1; k 4; s 9-same-row
k 23; sleep 3; k 4; sleep 1; k 21; s 10-shelf 3; k 22; k 22; s 11-shelf2; k 20; s 12-shelf-fav; k 23; s 13-picked 3; k 4; s 14-guide
k 82; k 19; k 23; s 15-apps 6; k 22; s 16-youtube; k 23; s 17-opened 12; adb shell am start -n $P/.MainActivity; s 18-back 5; k 4; s 19-guide 3
adb shell input keyevent 3; sleep 4; adb shell am start -n $P/.MainActivity; s 20-again 6
k 82; k 19 19 19; k 23; s 21-movies 10; k 23; s 22-detail 6; k 23; sleep 8; k 19; s 23-movie 1; k 4; s 24-after 4
adb logcat -d | grep -iE "flutter|tame|AndroidRuntime" | tail -150 > $O/logcat.txt
