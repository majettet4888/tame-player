set -x
O=/tmp/shots; P=com.tameplayer.tame_player
k(){ local x; for x in "$@"; do adb shell input keyevent $x; sleep .8; done; }
s(){ sleep ${2:-1.5}; adb exec-out screencap -p > $O/e-$1.png; }
t(){ adb shell input text "$1"; sleep 2.5; }
wipe(){ k 23; sleep 4; k 123; adb shell input keyevent $(printf '67 %.0s' $(seq 45)); sleep .5; }
adb shell settings put system accelerometer_rotation 0; adb shell wm size 1920x1080; adb shell wm density 320
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell settings put secure immersive_mode_confirmations confirmed; adb logcat -c; adb shell am start -n $P/.MainActivity; s 01-login 40
# server, second, user, pass, name; an address nobody has
k 19; sleep 2; k 23; sleep 8; t 'http://nosuch.invalid:8099'; s 02-typing 1; k 21 21 21 21 21 21; s 03-cursor-moved 1; k 21 21 21 21; s 03b-cursor 1; k 20; sleep 2; s 04-next 1
k 20 23; sleep .8; t wrong; k 20; sleep 2; k 23; sleep 4; t 'Pass1%s'; s 05-pass 1; k 20; sleep 2; s 06-all 1
k 20 20; s 07-on-button 1; k 23; s 08-working .1; s 09-no-address 9; k 23; s 10-back-on-server 1
wipe; t 'http://10.0.2.2:8099'; k 20; sleep 2; k 20 20 20 20 20; s 11-ready 1; k 23; s 12-wrong 5; k 23; s 13-on-user 1
wipe; t old; k 20; sleep 2; k 20 20 20; k 23; s 14-expired 5; k 23; k 19 19 19 19; s 15-up 1
wipe; t good; k 20; sleep 2; k 20 20 20; s 16-good-ready 1; k 23; s 17-in 12; k 23; sleep 3; k 23; s 18-full 5; k 4
adb shell am force-stop $P; sleep 1; adb shell am start -n $P/.MainActivity; s 19-reopened 22
adb logcat -d | grep -iE "flutter|tame|AndroidRuntime|FATAL" | tail -200 > $O/logcat.txt; tail -30 /tmp/shots/server.log
