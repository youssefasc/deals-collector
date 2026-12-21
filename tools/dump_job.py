"""نسخة من داتا المطابقة للمراجعة — مشفرة بمفتاح عام، والمفتاح الخاص مش موجود هنا خالص، فمحدش يقدر يقرا السجل.
مفيش ولا طلب لأي متجر."""
import base64, gzip, json, os, subprocess, sys
sys.path.insert(0, os.path.dirname(__file__))
from match_job import load
P, A, dec = load()
blob = gzip.compress(json.dumps({"P": P, "A": A, "dec": [[a, b, ok] for (a, b), ok in dec.items()]}, ensure_ascii=False).encode(), 9)
k = os.urandom(32).hex()
open("d.gz", "wb").write(blob)
enc = subprocess.run(["openssl", "enc", "-aes-256-cbc", "-pbkdf2", "-in", "d.gz", "-pass", "fd:0"], input=k.encode(), capture_output=True, check=True).stdout
wk = subprocess.run(["openssl", "pkeyutl", "-encrypt", "-pubin", "-inkey", os.path.join(os.path.dirname(__file__), "dump_pub.pem"),
                     "-pkeyopt", "rsa_padding_mode:oaep"], input=k.encode(), capture_output=True, check=True).stdout
os.remove("d.gz")
print("DUMPKEY " + base64.b64encode(wk).decode())
b = base64.b64encode(enc).decode()
for i in range(0, len(b), 50000):
    print("DUMP%05d %s" % (i // 50000, b[i:i + 50000]))
print("DUMPEND", len(b))
