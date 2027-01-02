"""منبّه جامع أمازون (بموافقة يوسف ٢ يناير ٢٠٢٧): بيشتغل جنب جامع البقالة اللي شغال طول الوقت.

مواعيد GitHub بتتأخر ساعات، فكل ١٠ دقايق بنبص: لو مفيش وردية أمازون شغالة أو مستنية، والراحة خلصت
(٣ ساعات بعد أي رفض)، بنبدأ وردية عادية. مش بيغيّر سرعة الطلبات ولا بيقصّر الراحة.
عشان حد الكتابة الشهري: لو سبقنا نصيب الشهر لحد دلوقتي بنستنى شوية قبل الوردية الجاية.
"""
import calendar
import json
import os
import sys
import time
import urllib.request
from datetime import datetime, timezone

API = "https://api.github.com/repos/" + os.environ.get("GITHUB_REPOSITORY", "youssefasc/deals-collector") + "/actions/workflows/amazon-browse.yml"
STATE = "https://orood-eg.vercel.app/api/amazon-api?browse=1"
MONTH = 9.0e6        # نصيب الشهر من الكتابة (الجامع بيقف عند ٩.٤ مليون والحد ١٠)
AHEAD = 250e3        # مسموح نسبق بوردية أو اتنين
REST = 600           # ١٠ دقايق على الأقل بين وردية واللي بعدها


def call(url, data=None, auth=False):
    h = {"User-Agent": "deals-collector-wake", "Accept": "application/json"}
    if auth:
        h["Authorization"] = "Bearer " + os.environ["GH_TOKEN"]
    r = urllib.request.Request(url, data=json.dumps(data).encode() if data is not None else None, headers=h)
    with urllib.request.urlopen(r, timeout=40) as f:
        b = f.read()
    return json.loads(b) if b else None


def ts(s):
    return datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp()


def decide(runs, state, now):
    """(نبدأ؟، السبب)"""
    if any(r["status"] != "completed" for r in runs):
        return False, "فيه وردية شغالة أو مستنية"
    if state is None:
        return None, "محتاجين حالة الجامع"
    if runs and now - ts(runs[0]["updated_at"]) < REST:
        return False, "الوردية لسه خالصة"
    b = state.get("browse") or {}
    if b.get("paused"):
        return False, f"واقف خالص ({b.get('reason')})"
    left = (b.get("wait") or 0) / 1000 - now
    if b.get("refusals") and left > 0:
        return False, f"راحة بعد رفض، فاضل {left / 60:.0f} دقيقة"
    w = state.get("writes") or {}
    d = datetime.fromtimestamp(now, timezone.utc)
    if w.get("month") != d.strftime("%Y-%m"):
        return False, "عدّاد الكتابة مش واضح"
    part = (d.day - 1 + (d.hour + d.minute / 60) / 24) / calendar.monthrange(d.year, d.month)[1]
    if w["total"] > MONTH * part + AHEAD:
        return False, f"سابقين نصيب الشهر في الكتابة ({w['total'] / 1e6:.2f} مليون)"
    return True, "مفيش وردية والراحة خلصت"


def once(now):
    runs = call(API + "/runs?per_page=10", auth=True)["workflow_runs"]
    go, why = decide(runs, None, now)
    if go is None:
        go, why = decide(runs, call(STATE), now)
    if go:
        call(API + "/dispatches", {"ref": "main"}, auth=True)
    return go, why


def main(seconds):
    end, last = time.time() + seconds, None
    while True:
        try:
            go, why = once(time.time())
            msg = ("بدأنا وردية أمازون: " if go else "") + why
        except Exception as e:
            msg = f"error {type(e).__name__} {str(e)[:80]}"
        if msg.split("،")[0] != last:
            last = msg.split("،")[0]
            print(time.strftime("== wake %H:%M"), msg, flush=True)
        if time.time() + 600 > end:
            return
        time.sleep(600)


if __name__ == "__main__":
    main(int(sys.argv[1]))
