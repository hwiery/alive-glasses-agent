// 템플 조작을 직접 처리한다: 스와이프 = ArrowUp/ArrowDown, 탭 = Enter (또는 GlobalHook).
// 각 페이지는 data.sel (선택 번호) 과 navCount() / navActivate(i) 를 제공한다.
// 뒤로(Backspace)는 기본 동작(이전 화면/닫기)을 그대로 둔다.

const HANDLED = new Set(['ArrowUp', 'ArrowDown', 'Enter', 'GlobalHook']);

export function navKeyDown(page, event) {
  const code = event && event.code;
  if (!HANDLED.has(code)) return;
  const n = page.navCount();
  if (n <= 0) return;
  const cur = Math.min(page.data.sel || 0, n - 1);
  if (code === 'ArrowDown') page.navSelect((cur + 1) % n);
  else if (code === 'ArrowUp') page.navSelect((cur - 1 + n) % n);
  else page.navActivate(cur);
}

export function navKeyUp(event) {
  const code = event && event.code;
  // 기본 동작(스크롤/포커스 이동)이 우리 선택과 겹치지 않게 막는다
  if (HANDLED.has(code) && event.preventDefault) event.preventDefault();
}

/** 선택이 보이도록 size 개짜리 창의 시작 위치를 계산한다. */
export function windowStart(sel, total, size) {
  if (total <= size) return 0;
  const half = Math.floor(size / 2);
  return Math.max(0, Math.min(sel - half, total - size));
}
