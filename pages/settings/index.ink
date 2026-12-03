<script def>
{
  "navigationBarTitleText": "설정",
  "description": "어떤 일이 생기면 알릴지 켜고 끈다. 폰 페이지와 같은 설정을 쓴다."
}
</script>

<script setup>
import wx from 'wx';
import { request, setToken } from '../../lib/api.js';
import { navKeyDown, navKeyUp, activateOnce } from '../../lib/nav.js';

const ROWS = [
  { key: 'enabled', label: '알림 전체' },
  { key: 'events.permission', label: '승인 요청' },
  { key: 'events.question', label: '질문' },
  { key: 'events.done', label: '작업 완료' },
  { key: 'events.error', label: '오류' },
  { key: 'clearPins', label: '고정 모두 해제' },
  { key: 'unpair', label: '연결 다시 하기' },
];

function get(obj, path) {
  return path.split('.').reduce((o, k) => (o ? o[k] : undefined), obj);
}

export default {
  data: {
    rows: [],
    sel: 0,
    notice: '',
  },

  onShow() {
    this.load();
  },

  async load() {
    try {
      const s = await request('/api/settings');
      this.settings = s;
      this.render();
      this.setData({ notice: s.pinned && s.pinned.length ? '고정 세션 ' + s.pinned.length + '개만 알림' : '모든 세션 알림' });
    } catch (e) {
      if (e.status === 401) {
        wx.redirectTo({ url: '/pages/pair/index' });
        return;
      }
      this.setData({ notice: e.message || '불러오기 실패' });
    }
  },

  render() {
    const s = this.settings || {};
    const sel = this.data.sel;
    this.setData({
      rows: ROWS.map((r, i) => {
        const v = get(s, r.key);
        return { key: r.key, label: r.label, val: typeof v === 'boolean' ? (v ? '켜짐' : '꺼짐') : '', on: i === sel };
      }),
    });
  },

  navCount() {
    return ROWS.length;
  },

  navSelect(sel) {
    this.setData({ sel });
    this.render();
  },

  async navActivate(i) {
    const row = ROWS[i];
    if (!row) return;
    if (row.key === 'unpair') {
      setToken('');
      wx.redirectTo({ url: '/pages/pair/index' });
      return;
    }
    let patch;
    if (row.key === 'clearPins') patch = { pinned: [] };
    else {
      const next = !get(this.settings, row.key);
      const [a, b] = row.key.split('.');
      patch = b ? { [a]: { [b]: next } } : { [a]: next };
    }
    try {
      await request('/api/settings', { method: 'PUT', body: patch });
      await this.load();
    } catch (e) {
      this.setData({ notice: '저장 실패: ' + (e.message || '') });
    }
  },

  onKeyDown(event) {
    navKeyDown(this, event);
  },

  onKeyUp(event) {
    navKeyUp(this, event);
  },

  tapRow(event) {
    const key = event.currentTarget.dataset.key;
    const i = ROWS.findIndex((r) => r.key === key);
    if (i >= 0) {
      this.navSelect(i);
      activateOnce(() => this.navActivate(i));
    }
  },
};
</script>

<page>
  <view class="page">
    <text class="title">알림 설정</text>
    <view
      class="row {{ item.on ? 'on' : '' }}"
      ink:for="{{ rows }}"
      ink:key="key"
      data-key="{{ item.key }}"
    >
      <text class="label">{{ item.label }}</text>
      <text class="val">{{ item.val }}</text>
    </view>
    <text class="notice">{{ notice }}</text>
  </view>
</page>

<style>
.page {
  width: 100%;
  height: 100%;
  padding: 10px 16px;
  box-sizing: border-box;
  background: #000000;
  color: #40ff5e;
  display: flex;
  flex-direction: column;
}
.title {
  font-size: 16px;
  font-weight: 500;
  margin-bottom: 4px;
}
.row {
  display: flex;
  flex-direction: row;
  justify-content: space-between;
  align-items: center;
  height: 34px;
  padding: 0 10px;
  margin: 2px 0;
  border: 1px solid rgba(64, 255, 94, 0.2);
  border-radius: 6px;
}
.row.on {
  border: 2px solid #40ff5e;
  background-color: rgba(64, 255, 94, 0.12);
}
.label {
  font-size: 14px;
}
.val {
  font-size: 12px;
  color: rgba(64, 255, 94, 0.75);
}
.notice {
  font-size: 11px;
  color: rgba(64, 255, 94, 0.6);
  margin-top: 4px;
}
</style>
