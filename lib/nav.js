// 템플 조작 처리.
// 실제 글래스는 손가락이 닿는 순간 GlobalHook(눌림 신호)을 먼저 보낸다. 이걸 탭으로 처리하면
// 스와이프·더블탭·뒤로가 전부 탭으로 바뀌므로 GlobalHook 은 무시한다.
// 동작은 손을 뗀 뒤 오는 onKeyUp 의 Enter(탭) / ArrowUp·ArrowDown(스와이프) 로만 한다.
// Backspace(뒤로)는 기본 동작을 그대로 둔다.
import { request, getToken } from './api.js';

// 시험 기간 동안 어떤 키가 오는지 Mac 브리지 로그에 남긴다
const DEBUG_KEYS = true;

function report(kind, event) {
  if (!DEBUG_KEYS || !getToken()) return;
  const code = (event && (event.code || event.key)) || '?';
  request('/api/debug/key', { method: 'POST', body: { kind, code }, timeout: 3000 }).catch(() => {});
}

// 탭 한 번에 여러 이벤트가 올 수 있어, 짧은 시간 안의 두 번째 실행은 무시한다
let lastActivate = 0;
export function activateOnce(fn) {
  const now = Date.now();
  if (now - lastActivate < 700) return;
  lastActivate = now;
  fn();
}

export function navKeyDown(page, event) {
  report('down', event);
}

export function navKeyUp(page, event) {
  report('up', event);
  const code = event && event.code;
  if (code !== 'ArrowUp' && code !== 'ArrowDown' && code !== 'Enter') return;
  if (event.preventDefault) event.preventDefault();
  const n = page.navCount();
  if (n <= 0) return;
  const cur = Math.min(page.data.sel || 0, n - 1);
  if (code === 'ArrowDown') page.navSelect((cur + 1) % n);
  else if (code === 'ArrowUp') page.navSelect((cur - 1 + n) % n);
  else activateOnce(() => page.navActivate(cur));
}

/** 선택이 보이도록 size 개짜리 창의 시작 위치를 계산한다. */
export function windowStart(sel, total, size) {
  if (total <= size) return 0;
  const half = Math.floor(size / 2);
  return Math.max(0, Math.min(sel - half, total - size));
}
