"""آخر فحص (على جيت هب): النسخة الموقعة اللي هتتبعت للناس، من لينك التحميل نفسه، على السيرفر الحقيقي.
بيسطب النسخة القديمة ← يحدّثها ← يجرب الدخول برقم غلط ← يبدأ تسجيل حساب من غير ما يكمله."""
import re
import subprocess
import sys
import time

P, fail = "eg.orood.app", 0


def adb(*a, t=120):
    return subprocess.run(["adb", *a], capture_output=True, text=True, timeout=t).stdout


def sh(c):
    return adb("shell", c)


def parse(x):
    r = re.finditer(r'<node [^>]*?text="([^"]*)"[^>]*?class="([^"]*)"[^>]*?content-desc="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x); return [(m[1] or m[3], m[2], tuple(map(int, m.groups()[3:7]))) for m in r]


def nodes():
    for _ in range(4):
        sh("rm -f /sdcard/u.xml; uiautomator dump /sdcard/u.xml"); x = sh("cat /sdcard/u.xml")
        if "<node" in x:
            return parse(x)
        time.sleep(2)
    return []


def find(t, s=25, last=False):
    end = time.time() + s
    while time.time() < end:
        r = [n for n in nodes() if t in n[0]]
        if r:
            return r[-1 if last else 0]
        time.sleep(1)


def mid(n):
    a, b, c, d = n[2]
    return (a + c) // 2, (b + d) // 2


def tap(n):
    sh("input tap %d %d" % mid(n)); time.sleep(1.2)


def hide():
    if "mInputShown=true" in sh("dumpsys input_method | grep mInputShown"):
        sh("input keyevent 4"); time.sleep(1.5)


def field(i, v):
    f = sorted((n for n in nodes() if n[1].endswith("EditText")), key=lambda n: n[2][1]); tap(f[i]); sh("input text " + v); time.sleep(1.5); hide()


def shot(n):
    open(f"out/shots/{n}.png", "wb").write(subprocess.run(["adb", "exec-out", "screencap", "-p"], capture_output=True).stdout)


def ok(n, v, more=""):
    global fail
    print("FINAL", n, "ok" if v else "FAILED", more, flush=True); fail |= not v
    if not v:
        shot("FAIL_" + re.sub(r"\W", "_", n)); print([x[0] for x in nodes() if x[0]][:40])


def ver():
    d = sh(f"dumpsys package {P}"); return re.findall(r"versionCode=(\d+)", d)[:1], re.findall(r"versionName=(\S+)", d)[:1]


adb("wait-for-device"); time.sleep(20)
for c in ("settings put global hide_error_dialogs 1", "settings put secure show_ime_with_hard_keyboard 1", "svc power stayon true", "input keyevent HOME"):
    sh(c)
print("Android", sh("getprop ro.build.version.release").strip())
ok("install previous", "Success" in adb("install", "prev.apk"), str(ver()))
sh(f"am start -W -n {P}/.MainActivity"); ok("previous opens", find("تسجيل حساب جديد", 60)); sh(f"am force-stop {P}"); first = sh(f"dumpsys package {P} | grep firstInstallTime").strip()
ok("update over it", "Success" in adb("install", "-r", "Orood.apk"), str(ver())); ok("data kept", first and first == sh(f"dumpsys package {P} | grep firstInstallTime").strip())
if int(sh("getprop ro.build.version.sdk") or 0) >= 33:
    sh(f"pm grant {P} android.permission.POST_NOTIFICATIONS")
adb("logcat", "-c"); print(sh(f"am start -W -n {P}/.MainActivity | grep TotalTime").strip()); ok("opens", find("تسجيل حساب جديد", 60)); shot("login")
field(0, "01000000000"); ok("typed number shows", find("01000000000", 8)); shot("typing"); field(1, "135792"); tap(find("تسجيل الدخول", last=True)); ok("real server answers a wrong login", find("غير صحيح", 25)); shot("wrong")
tap(find("تسجيل حساب جديد")); ok("sign-up page", find("إنشاء حساب جديد")); f = sorted((n for n in nodes() if n[1].endswith("EditText")), key=lambda n: n[2][1]); ok("4 fields", len(f) == 4, str(len(f)))
field(0, "Android%stest"); field(2, "482915"); field(3, "482915"); tap(find("متابعة")); v = find("فتح تليجرام", 25, last=True); ok("real sign-up starts and asks for Telegram", v); time.sleep(5); ok("keeps waiting", find("في انتظار التأكيد", 10)); shot("verify")
if v:
    tap(v); time.sleep(6); print("opened:", re.findall(r"mResumedActivity.*|topResumedActivity.*", sh("dumpsys activity activities"))[:1]); shot("telegram"); sh(f"am start -n {P}/.MainActivity"); time.sleep(2); tap(find("تغيير الرقم")); ok("cancel", find("إنشاء حساب جديد"))
j = [x.strip() for x in sh("dumpsys jobscheduler").splitlines() if "JOB " in x and P in x and "SystemJobService" in x]; ok("background check scheduled", j, j[0][:120] if j else sh(f"dumpsys jobscheduler | grep {P} | head -5"))      # ووركمانجر بيجدول كل فحص لوحده
c = adb("logcat", "-d", "-s", "AndroidRuntime:E"); ok("no crashes", "FATAL" not in c, c[-1500:] if "FATAL" in c else ""); sys.exit(fail)
