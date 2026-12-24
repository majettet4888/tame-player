set -x
O=/tmp/shots; P=com.tameplayer.tame_player
k(){ local x; for x in "$@"; do adb shell input keyevent $x; sleep .6; done; }
s(){ sleep ${2:-2}; adb exec-out screencap -p > $O/e-$1.png; adb shell dumpsys activity activities | grep -m1 -E "topResumedActivity|mResumedActivity" | sed "s/^/$1 /" >> $O/top.txt; }
adb shell settings put system accelerometer_rotation 0; adb shell wm size 1920x1080; adb shell wm density 240
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -n $P/.MainActivity
s 1-intro 5; sleep 18; s 2-guide
again(){ adb shell am force-stop $P; sleep 1; adb shell am start -n $P/.MainActivity; sleep ${1:-24}; }
bad(){ adb logcat -d | grep -cE "ANR in $P|Fatal signal.*tame|FATAL EXCEPTION"; }
# changing channels in multiview, over and over, small and big
again; k 23; sleep 1; k 23; sleep 1; k 20 20 20 23; sleep 3; k 23; sleep 8; s 30-change-0 1
for c in $(seq 30); do k 23 22 23; sleep .5; [ $((c%2)) = 0 ] && k 20; for y in $(seq $((c%6))); do adb shell input keyevent 22; done; k 23; sleep $((2+c%4)); [ $((c%5)) = 0 ] && k 22; [ $((c%6)) = 0 ] && { s 30-change-$c 1; k 23 22 22 23; }; echo "change $c pid=$(adb shell pidof $P) bad=$(bad)" >> $O/starts.txt; done
adb shell dumpsys media.audio_flinger | grep -E "Tracks|active|tame" | head -20 > $O/audio.txt; s 31-changed 3; k 4 22 23; s 32-left 6
adb shell dumpsys dropbox --print data_app_anr | head -400 > $O/anr.txt; adb shell dumpsys dropbox --print data_app_native_crash | head -300 > $O/crash.txt

adb logcat -d | grep -iE "flutter|tame|AndroidRuntime|ANR|DEBUG" | tail -400 > $O/logcat.txt
