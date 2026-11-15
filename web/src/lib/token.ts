/** Mints an Apple Music developer token (ES256 JWT) in the browser from a MusicKit .p8 key. The key is never stored. */
export async function mintDeveloperToken(p8: string, keyId: string, teamId: string, opts: { days?: number; origins?: string[] } = {}): Promise<string> {
  const b64 = p8.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');
  const der = Uint8Array.from(atob(b64), c => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
  const now = Math.floor(Date.now() / 1000);
  const days = Math.min(opts.days ?? 180, 182);
  const header = { alg: 'ES256', kid: keyId.trim(), typ: 'JWT' };
  const payload: Record<string, unknown> = { iss: teamId.trim(), iat: now, exp: now + days * 86400 };
  if (opts.origins?.length) payload.origin = opts.origins;
  const enc = (o: unknown) => b64url(new TextEncoder().encode(JSON.stringify(o)));
  const data = enc(header) + '.' + enc(payload);
  const sig = new Uint8Array(await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, new TextEncoder().encode(data)));
  return data + '.' + b64url(sig);
}

function b64url(bytes: Uint8Array) {
  let s = '';
  bytes.forEach(b => (s += String.fromCharCode(b)));
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export function tokenInfo(token: string | undefined | null): { exp: number; iss: string; kid: string; origin?: string[] } | null {
  if (!token) return null;
  try {
    const [h, p] = token.split('.');
    const dec = (s: string) => JSON.parse(atob(s.replace(/-/g, '+').replace(/_/g, '/')));
    const header = dec(h), payload = dec(p);
    return { exp: payload.exp, iss: payload.iss, kid: header.kid, origin: payload.origin };
  } catch { return null; }
}
