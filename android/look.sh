#!/bin/bash
# شكل التطبيق على موبايل صغير، وبخط كبير، وعلى تابلت — على جيت هب بس
P=eg.orood.app; mkdir -p out/shots; python3 android/proxy.py > out/proxy.log 2>&1 & sleep 1
adb wait-for-device; adb root >/dev/null 2>&1; sleep 5; adb wait-for-device
adb shell settings put global hide_error_dialogs 1; adb shell svc power stayon true; adb shell settings put system accelerometer_rotation 0; sleep 20; adb shell input keyevent HOME
adb install -r -t -g apks/qa.apk; adb shell cmd overlay enable com.android.internal.systemui.navbar.threebutton; sleep 4
shot() { n=$1; w=$2; shift 2; adb shell am force-stop $P; adb shell am start -W -n $P/.MainActivity --es proxy http://10.0.2.2:8899 "$@" >/dev/null; sleep $w; adb exec-out screencap -p > out/shots/$n.png; }
all() { c=$1; shot ${c}_home 16 --es mock user; shot ${c}_deals 12 --es mock user --es route deals; shot ${c}_item 12 --es mock user --es route p/hyperone:6223000350027; shot ${c}_mine 22 --es mock user --es route mine --es seed 1; shot ${c}_list 24 --es mock user --es route mine --es seed 1 --es sec list; shot ${c}_login 7 --es mock out; shot ${c}_admin 7 --es mock admin --es route admin; shot ${c}_stores 7 --es mock admin --es route a/stores; shot ${c}_feat 7 --es mock admin --es route a/features; shot ${c}_cats 6 --es mock user --es route cats; }
adb shell wm size 720x1600; adb shell wm density 320; sleep 6; adb shell settings put system font_scale 1.0; all s360
adb shell settings put system font_scale 1.3; sleep 4; all big
adb shell wm size 720x1280; adb shell wm density 360; adb shell settings put system font_scale 1.0; sleep 6; all s320
adb shell wm size 1600x2560; adb shell wm density 320; sleep 6; all tab
adb shell wm size reset; adb shell wm density reset; echo "crashes: $(adb logcat -d -s AndroidRuntime:E | grep -c 'FATAL EXCEPTION')"; adb logcat -d -s AndroidRuntime:E | head -30; ls out/shots | wc -l
