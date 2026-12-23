set -x
O=/tmp/shots; P=com.tameplayer.tame_player
k(){ for x in "$@"; do adb shell input keyevent $x; sleep .6; done; }
s(){ sleep ${2:-2}; adb exec-out screencap -p > $O/e-$1.png; adb shell dumpsys activity activities | grep -m1 -E "topResumedActivity|mResumedActivity" | sed "s/^/$1 /" >> $O/top.txt; }
adb shell settings put system accelerometer_rotation 0; adb shell wm size 1920x1080; adb shell wm density 240
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -n $P/.MainActivity
s 1-intro 5; sleep 18; s 2-guide
adb shell input keyevent --longpress 22; s 3-hold-right; k 4
k 22 22; k 22; s 4-later; adb shell input keyevent --longpress 4; s 5-hold-back; k 4; s 6-guide
k 4; s 7-full; k 21; s 8-shelf 3; k 22 22; s 9-shelf2; k 23; s 10-picked 3; k 4; s 11-guide
k 82; k 19; k 23; s 12-apps 6; k 22; s 13-youtube; k 23; s 14-opened 12; adb shell am start -n $P/.MainActivity; s 15-back 5; k 4; s 16-guide 3
adb shell input keyevent 3; sleep 4; adb shell am start -n $P/.MainActivity; s 17-again 6
k 82; k 19 19 19; k 23; s 18-movies 10; k 23; s 19-detail 6; k 23; sleep 8; k 19; s 20-movie; k 4; s 21-after 4
adb logcat -d | grep -iE "flutter|tame|AndroidRuntime" | tail -150 > $O/logcat.txt
