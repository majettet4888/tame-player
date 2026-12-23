set -x
O=/tmp/shots; P=com.tameplayer.tame_player
k(){ for x in "$@"; do adb shell input keyevent $x; sleep .6; done; }
s(){ sleep ${2:-2}; adb exec-out screencap -p > $O/e-$1.png; adb shell dumpsys activity activities | grep -m1 -E "topResumedActivity|mResumedActivity" | sed "s/^/$1 /" >> $O/top.txt; }
adb shell settings put system accelerometer_rotation 0; adb shell wm size 1920x1080; adb shell wm density 240
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -n $P/.MainActivity
s 1-intro 5; sleep 18; s 2-guide
k 82; s 3-menu; k 19; s 4-on-apps; k 23; s 5-apps 6
k 22; s 6-youtube; k 23; s 7-opened 10
adb shell am start -n $P/.MainActivity; s 8-back 5
k 4; s 9-guide 6
adb shell cmd package query-activities -a android.intent.action.MAIN -c android.intent.category.LAUNCHER --brief | head -60 > $O/launchers.txt
adb shell input keyevent 3; s 10-home 4
adb shell am start -n $P/.MainActivity; s 11-again 8
k 82; k 19 19 19; k 23; s 12-movies 8; k 19; k 22; k 23; sleep 2; k 19; s 13-speak 4; k 4; s 14-after 2
adb logcat -d | grep -iE "flutter|tame|AndroidRuntime" | tail -150 > $O/logcat.txt
