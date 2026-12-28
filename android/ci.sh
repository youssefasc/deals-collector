#!/bin/bash
# اختبار التطبيق على موبايل أندرويد تجريبي وتصوير كل الشاشات. بيشتغل على جيت هب بس
API=$1; P=eg.orood.app; mkdir -p out/shots; fail=0
python3 android/proxy.py > out/proxy.log 2>&1 & sleep 1
adb wait-for-device; adb root >/dev/null 2>&1; sleep 5; adb wait-for-device
adb shell settings put global hide_error_dialogs 1; adb shell settings put secure show_ime_with_hard_keyboard 1; adb shell settings put global auto_time 0; adb shell svc power stayon true
adb shell settings put global sysui_demo_allowed 1; adb shell am broadcast -a com.android.systemui.demo -e command enter >/dev/null; adb shell am broadcast -a com.android.systemui.demo -e command clock -e hhmm 0941 >/dev/null; adb shell am broadcast -a com.android.systemui.demo -e command network -e wifi show -e level 4 -e mobile hide >/dev/null
echo "Android $(adb shell getprop ro.build.version.release) $(adb shell wm size)"
sleep 25; adb shell am force-stop com.google.android.apps.nexuslauncher; adb shell input keyevent HOME; sleep 5
adb install -r -t apks/debug.apk; adb install -r -t apks/test.apk
for t in ${2:-a_drop b_drop_again c_message d_card e_search f_list g_list_again h_signup i_forgot i_sub j_admin k_images}; do
  case $t in b_*|g_*) ;; *) adb shell pm clear $P >/dev/null;; esac
  adb logcat -c; adb shell rm -f /data/local/tmp/shot_FAIL.png
  timeout 420 adb shell am instrument -w -e class $P.UiTest#$t $P.test/androidx.test.runner.AndroidJUnitRunner > out/$t.txt 2>&1
  if grep -q "^OK (" out/$t.txt; then echo "TEST $t ok $(grep '^Time' out/$t.txt)"; else echo "TEST $t FAILED"; fail=1; grep -vE "^INSTR|OROOD SEEN" out/$t.txt | grep -v '^$' | head -14; adb logcat -d -b crash,main,system | grep -E 'FATAL|AndroidRuntime|has died|lowmemory|lmkd|am_kill|OutOfMemory|Out of memory|DEBUG  *:|SIG[A-Z]+|art  *: .*(abort|throw)' | tail -40 | cut -c1-220 | tee out/$t.log; adb pull /data/local/tmp/shot_FAIL.png out/shots/FAIL_$t.png >/dev/null 2>&1; fi
  grep -oE "OROOD .*" out/$t.txt | head -70
done
for f in $(adb shell ls /data/local/tmp/ | tr -d '\r' | grep ^shot_); do adb pull /data/local/tmp/$f out/shots/${f#shot_} >/dev/null 2>&1; done
[ -n "$2" ] && exit $fail

echo "=== النسخة النهائية (بعد الضغط) بحساب وهمي"
adb uninstall $P.test >/dev/null; adb uninstall $P >/dev/null; adb install -r -t -g apks/qa.apk; adb logcat -c
shot() { n=$1; w=$2; shift 2; adb shell cmd statusbar collapse >/dev/null 2>&1; adb shell am force-stop $P; adb shell input tap 540 1000; adb shell am start -W -n $P/.MainActivity --es proxy http://10.0.2.2:8899 "$@" | grep -E "TotalTime|Error"; sleep $w; adb exec-out screencap -p > out/shots/q_$n.png; }
shot home 16 --es mock user; shot deals 14 --es mock user --es route deals; shot cats 6 --es mock user --es route cats; shot stores 8 --es mock user --es route stores
shot item 14 --es mock user --es route p/hyperone:6223000350027; shot item_low 14 --es mock user --es route p/talabat:942986; shot item_bf 16 --es mock user --es route p/breadfast:42373819
shot mine 24 --es mock user --es route mine --es seed 1; shot notes 22 --es mock user --es route mine --es seed 1 --es sec notes; shot list 26 --es mock user --es route mine --es seed 1 --es sec list
adb shell input swipe 500 1700 500 500 300; sleep 3; adb exec-out screencap -p > out/shots/q_list2.png
shot login 8 --es mock out; shot msg 10 --es mock user --es msg 1; shot admin 8 --es mock admin --es route admin
shot home2 16 --es mock user; adb shell input swipe 500 1900 500 500 300; sleep 4; adb exec-out screencap -p > out/shots/q_home2.png

echo "=== الفحص والتطبيق مقفول"
python3 - <<'PY'
import json, urllib.parse, urllib.request
u = "https://orood-eg.vercel.app/api/feed?p=" + urllib.parse.quote("deals_feed?select=id,store,title,image,price,list_price&store=eq.hyperone&image=not.is.null&order=discount_pct.desc&limit=1", safe="")
p = json.load(urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "OroodApp-test"}), timeout=60))[0]; p["price"] = float(p["price"]) + 20; json.dump([p], open("favs.json", "w")); print("PRODUCT", p["id"], p["price"])
PY
adb shell am force-stop $P; adb shell am start -W -n $P/.MainActivity --es mock user >/dev/null; sleep 12; adb shell input keyevent HOME; sleep 2
D=/data/data/$P/files; U=$(adb shell stat -c %U $D | tr -d '\r'); adb push favs.json /data/local/tmp/favs.json >/dev/null; adb shell "cp /data/local/tmp/favs.json $D/favs.json; chown $U:$U $D/favs.json; restorecon $D/favs.json; rm -f $D/marks.json $D/notes.json"
adb shell am kill $P; sleep 3; echo "process: [$(adb shell pidof $P)]"; adb shell cmd notification 2>/dev/null | head -0
adb shell date @$(( $(date +%s) + 1500 )) >/dev/null; adb shell dumpsys jobscheduler | grep -E "JOB .*$P" | head -4
J=$(adb shell dumpsys jobscheduler | grep -E "JOB .*$P" | head -1 | sed -E 's|.*/([0-9]+):.*|\1|' | tr -d '\r'); adb shell cmd jobscheduler run -f $P $J; adb shell cmd jobscheduler run -f -n androidx.work.systemjobscheduler $P $J; sleep 25
echo "process: [$(adb shell pidof $P)]"; if adb shell dumpsys notification --noredact | grep -m1 "السعر نزل"; then echo "TEST background ok"; else echo "TEST background FAILED"; fail=1; adb logcat -d | grep -E "WM-|JobScheduler" | tail -30; fi
adb shell cmd statusbar expand-notifications; sleep 3; adb exec-out screencap -p > out/shots/q_bg_notif.png; adb shell cmd statusbar collapse
echo "crashes: $(adb logcat -d -s AndroidRuntime:E | grep -c "FATAL EXCEPTION")"; adb logcat -d -s AndroidRuntime:E | head -40; ls out/shots | wc -l; echo "proxy: $(curl -s localhost:8899/stats)"; head -20 out/proxy.log
exit $fail
