#!/usr/bin/env bash
# تجربة: فتح تطبيق بريدفاست على محاكي وقراءة الشاشة (عناصر الواجهة + صورة). قراءة بس، من غير تسجيل دخول.
set -x
OUT=out; mkdir -p $OUT
adb wait-for-device
if ls apk/*.apk >/dev/null 2>&1; then
  n=$(ls apk/*.apk | wc -l)
  if [ "$n" -gt 1 ]; then adb install-multiple -r -g apk/*.apk; else adb install -r -g apk/*.apk; fi
fi
adb shell pm list packages | grep -i breadfast | tee $OUT/pkg.txt
adb shell getprop ro.product.cpu.abilist > $OUT/abi.txt
adb shell getprop ro.dalvik.vm.native.bridge >> $OUT/abi.txt
adb logcat -c
T0=$(date +%s)
sleep 20
COMP=$(adb shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER com.breadfast | tail -1 | tr -d '\r')
echo "launcher: $COMP"
adb shell am start -W -n "$COMP" || adb shell monkey -p com.breadfast -c android.intent.category.LAUNCHER 1
sleep 8
adb logcat -d -b crash > $OUT/crash.txt
adb logcat -d > $OUT/launch_log.txt
adb shell pidof com.breadfast > $OUT/pid.txt
for i in 1 2 3 4 5 6; do
  sleep 12
  adb exec-out screencap -p > $OUT/screen_$i.png
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 && adb pull /sdcard/ui.xml $OUT/ui_$i.xml >/dev/null 2>&1
  adb shell dumpsys activity activities | grep -m1 -i "ResumedActivity" >> $OUT/activity.txt
done
echo "launch_to_last_capture_s=$(( $(date +%s) - T0 ))" > $OUT/timing.txt
adb shell dumpsys meminfo com.breadfast | head -30 > $OUT/meminfo.txt
adb logcat -d -b crash >> $OUT/crash.txt
adb logcat -d > $OUT/logcat.txt
echo '----- CRASH -----'; cat $OUT/crash.txt | head -60; echo '----- ABI -----'; cat $OUT/abi.txt; grep -iE 'breadfast|FATAL|native bridge|houdini|ndk_translation' $OUT/launch_log.txt | head -80
true
echo '----- RESULT -----'
echo "pid: $(adb shell pidof com.breadfast)"
cat $OUT/activity.txt
for f in $OUT/ui_*.xml; do echo "== $f"; grep -o 'text="[^"]\+"' "$f" | sort -u | head -30; done
true
