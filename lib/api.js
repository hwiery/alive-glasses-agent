// alive-glasses 브리지 호출. 브리지 주소는 비밀이 아니므로 패키지에 둔다.
// 토큰은 페어링으로 받아 기기 저장소에만 둔다.

// 먼저 성공한 주소를 기억해 다음부터 그것부터 쓴다.
// HTTPS 주소는 Tailscale 관리 화면에서 HTTPS 인증서를 켜고 `tailscale serve` 를 설정해야 동작한다.
export const BASE_URLS = [
  'http://100.124.106.0:3142',
  'https://mufin-macstudio.tail82f044.ts.net',
];

export const VERSION = '7';
const TOKEN_KEY = 'alive.token';
const BASE_KEY = 'alive.base';

function read(key) {
  try { return localStorage.getItem(key) || ''; } catch (e) { return ''; }
}
function write(key, v) {
  try { if (v) localStorage.setItem(key, v); else localStorage.removeItem(key); } catch (e) { /* 저장 실패는 무시 */ }
}

export function getToken() { return read(TOKEN_KEY); }
export function setToken(t) { write(TOKEN_KEY, t); }

function orderedBases() {
  const saved = read(BASE_KEY);
  return saved && BASE_URLS.includes(saved) ? [saved, ...BASE_URLS.filter((b) => b !== saved)] : BASE_URLS.slice();
}

export class ApiError extends Error {
  constructor(message, status) {
    super(message);
    this.status = status;
  }
}

/** 주소 후보를 차례로 시도. 네트워크 오류일 때만 다음 주소로 넘어간다. */
export async function request(path, { method = 'GET', body, auth = true, timeout = 8000 } = {}) {
  const headers = { 'Content-Type': 'application/json', 'X-Alive-Version': VERSION };
  if (auth) {
    const t = getToken();
    if (!t) throw new ApiError('연결되지 않음', 401);
    headers.Authorization = 'Bearer ' + t;
  }
  let lastErr = null;
  for (const base of orderedBases()) {
    let res;
    try {
      res = await fetch(base + path, { method, headers, body: body ? JSON.stringify(body) : undefined, timeout });
    } catch (e) {
      lastErr = e;
      continue;
    }
    write(BASE_KEY, base);
    let data = {};
    try { data = await res.json(); } catch (e) { data = {}; }
    if (res.status === 401 && auth) setToken('');
    if (!res.ok) throw new ApiError(data.error || ('오류 ' + res.status), res.status);
    return data;
  }
  throw new ApiError('Mac 에 연결할 수 없음' + (lastErr && lastErr.message ? ' (' + lastErr.message + ')' : ''), 0);
}

export const STATE_MARK = {
  waiting: '!',
  error: 'x',
  active: '>',
  idle: '-',
  listening: '-',
};

/** 녹음 파일을 Mac 으로 보내 받아쓴다. */
export async function uploadAudio(blob, mimeType) {
  const t = getToken();
  if (!t) throw new ApiError('연결되지 않음', 401);
  const body = await blob.arrayBuffer();
  let lastErr = null;
  for (const base of orderedBases()) {
    let res;
    try {
      res = await fetch(base + '/api/transcribe', {
        method: 'POST',
        headers: { 'Content-Type': mimeType || 'audio/wav', Authorization: 'Bearer ' + t, 'X-Alive-Version': VERSION },
        body,
        timeout: 60000,
      });
    } catch (e) {
      lastErr = e;
      continue;
    }
    let data = {};
    try { data = await res.json(); } catch (e) { data = {}; }
    if (!res.ok) throw new ApiError(data.error || ('오류 ' + res.status), res.status);
    return String(data.text || '').trim();
  }
  throw new ApiError('Mac 에 연결할 수 없음' + (lastErr && lastErr.message ? ' (' + lastErr.message + ')' : ''), 0);
}
