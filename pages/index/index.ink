<script def>
{
  "navigationBarTitleText": "Alive",
  "description": "Claude Code 세션 목록. 응답이 필요한 세션이 맨 위에 온다."
}
</script>

<script setup>
import wx from 'wx';
import { request, getToken, STATE_MARK, VERSION } from '../../lib/api.js';
import { navKeyDown, navKeyUp, windowStart, activateOnce } from '../../lib/nav.js';

const REFRESH_MS = 6000;
const VISIBLE = 6;
const SETTINGS_ID = '__settings';

export default {
  data: {
    rows: [],
    sel: 0,
    status: '불러오는 중',
    version: 'v' + VERSION,
    waitingCount: 0,
    more: '',
  },

  onShow() {
    if (!getToken()) {
      wx.redirectTo({ url: '/pages/pair/index' });
      return;
    }
    this.load();
    this.startTimer();
  },

  onHide() {
    this.stopTimer();
  },

  onUnload() {
    this.stopTimer();
  },

  startTimer() {
    this.stopTimer();
    this.timer = setInterval(() => this.load(), REFRESH_MS);
  },

  stopTimer() {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = null;
    }
  },

  async load() {
    try {
      const data = await request('/api/sessions');
      const items = (data.sessions || []).slice(0, 20).map((s) => ({
        id: s.id,
        label: (s.pinned ? '* ' : '') + s.label,
        mark: STATE_MARK[s.state] || '-',
        stateText: s.stateText,
      }));
      items.push({ id: SETTINGS_ID, label: '설정', mark: '', stateText: '' });
      this.items = items;
      // 새로고침으로 순서가 바뀌어도 같은 세션을 계속 가리킨다
      const keepId = this.selId;
      let sel = keepId ? items.findIndex((x) => x.id === keepId) : 0;
      if (sel < 0) sel = 0;
      const waitingCount = items.filter((s) => s.mark === '!').length;
      this.setData({
        waitingCount,
        status: items.length > 1 ? (waitingCount ? '응답 필요 ' + waitingCount : '세션 ' + (items.length - 1)) : '최근 세션 없음',
      });
      this.navSelect(sel);
    } catch (e) {
      if (e.status === 401) {
        wx.redirectTo({ url: '/pages/pair/index' });
        return;
      }
      this.setData({ status: e.message || '불러오기 실패' });
    }
  },

  navCount() {
    return (this.items || []).length;
  },

  navSelect(sel) {
    const items = this.items || [];
    this.selId = items[sel] ? items[sel].id : null;
    const start = windowStart(sel, items.length, VISIBLE);
    const rows = items.slice(start, start + VISIBLE).map((x, i) => ({ ...x, on: start + i === sel }));
    const hidden = items.length - rows.length;
    this.setData({ rows, sel, more: hidden > 0 ? (sel + 1) + '/' + items.length : '' });
  },

  navActivate(i) {
    const item = (this.items || [])[i];
    if (!item) return;
    if (item.id === SETTINGS_ID) wx.navigateTo({ url: '/pages/settings/index' });
    else wx.navigateTo({ url: '/pages/session/index?sessionId=' + item.id });
  },

  onKeyDown(event) {
    navKeyDown(this, event);
  },

  onKeyUp(event) {
    navKeyUp(this, event);
  },

  tapRow(event) {
    const id = event.currentTarget.dataset.id;
    const i = (this.items || []).findIndex((x) => x.id === id);
    if (i >= 0) activateOnce(() => this.navActivate(i));
  },
};
</script>

<page>
  <view class="page">
    <view class="head">
      <text class="title">Alive <text class="ver">{{ version }}</text></text>
      <text class="status {{ waitingCount ? 'hot' : '' }}">{{ status }}</text>
    </view>
    <view class="list">
      <view
        class="item {{ item.on ? 'on' : '' }}"
        ink:for="{{ rows }}"
        ink:key="id"
        data-id="{{ item.id }}"
      >
        <text class="mark">{{ item.on ? '▶' : item.mark }}</text>
        <text class="name">{{ item.label }}</text>
        <text class="state">{{ item.stateText }}</text>
      </view>
    </view>
    <text class="more" ink:if="{{ more }}">{{ more }}</text>
  </view>
</page>

<style>
.page {
  width: 100%;
  height: 100%;
  padding: 12px 16px;
  box-sizing: border-box;
  background: #000000;
  color: #40ff5e;
  display: flex;
  flex-direction: column;
}
.head {
  display: flex;
  flex-direction: row;
  align-items: baseline;
  justify-content: space-between;
  border-bottom: 1px solid rgba(64, 255, 94, 0.3);
  padding-bottom: 6px;
  margin-bottom: 6px;
}
.title {
  font-size: 22px;
  font-weight: 500;
}
.ver {
  font-size: 11px;
  color: rgba(64, 255, 94, 0.5);
}
.status {
  font-size: 12px;
  color: rgba(64, 255, 94, 0.6);
}
.status.hot {
  color: #40ff5e;
}
.list {
  display: flex;
  flex-direction: column;
}
.item {
  display: flex;
  flex-direction: row;
  align-items: center;
  height: 36px;
  padding: 0 10px;
  margin: 2px 0;
  border: 1px solid rgba(64, 255, 94, 0.2);
  border-radius: 6px;
}
.item.on {
  border: 2px solid #40ff5e;
  background-color: rgba(64, 255, 94, 0.12);
}
.mark {
  width: 18px;
  font-size: 13px;
  font-weight: 500;
}
.name {
  flex: 1;
  font-size: 16px;
  overflow: hidden;
  white-space: nowrap;
  text-overflow: ellipsis;
}
.state {
  font-size: 12px;
  color: rgba(64, 255, 94, 0.7);
  margin-left: 8px;
}
.more {
  font-size: 10px;
  color: rgba(64, 255, 94, 0.5);
  text-align: right;
  margin-top: 2px;
}
</style>
