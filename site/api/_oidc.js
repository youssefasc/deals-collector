// تحقق إن الطلب جاي من تشغيلة GitHub Actions الحقيقية بتاعة الريبو (نفس منطق الجامع القديم، نسخة مشتركة)
// التشغيل مسموح بس لتشغيلة GitHub Actions الحقيقية من ريبو youssefasc/deals-collector (توكن OIDC موقّع من GitHub — مفيش أي سر محفوظ)
const ISS = 'https://token.actions.githubusercontent.com', REPO = 'youssefasc/deals-collector';
let jwks = { at: 0, keys: [] };
const b64u = s => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - s.length % 4) % 4)), c => c.charCodeAt(0));
export async function fromGitHub(req, AUD) {
  try {
    const tok = (req.headers.get('authorization') || '').replace(/^Bearer /, '');
    const [h, p, sig] = tok.split('.');
    if (!sig) return false;
    const head = JSON.parse(new TextDecoder().decode(b64u(h))), body = JSON.parse(new TextDecoder().decode(b64u(p)));
    if (head.alg !== 'RS256' || body.iss !== ISS || body.aud !== AUD || body.repository !== REPO || body.ref !== 'refs/heads/main'
        || !(body.exp * 1000 > Date.now())) return false;
    if (Date.now() - jwks.at > 3600e3 || !jwks.keys.some(k => k.kid === head.kid))
      jwks = { at: Date.now(), keys: (await (await fetch(ISS + '/.well-known/jwks')).json()).keys || [] };
    const jwk = jwks.keys.find(k => k.kid === head.kid);
    if (!jwk) return false;
    const key = await crypto.subtle.importKey('jwk', { kty: jwk.kty, n: jwk.n, e: jwk.e, alg: 'RS256', ext: true },
      { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify']);
    return await crypto.subtle.verify('RSASSA-PKCS1-v1_5', key, b64u(sig), new TextEncoder().encode(h + '.' + p));
  } catch (e) { return false; }
}
