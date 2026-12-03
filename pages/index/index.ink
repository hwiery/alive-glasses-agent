<script def>
{
  "navigationBarTitleText": "Alive",
  "description": "Claude Code 세션 목록. 모바일 open-alive 와 같은 카드 모양. 승인 필요가 맨 위."
}
</script>

<script setup>
import wx from 'wx';
import { request, getToken, VERSION } from '../../lib/api.js';
import { navKeyDown, navKeyUp, windowStart, activateOnce } from '../../lib/nav.js';

// 보이는 동안만 3초마다 새로고침 (배터리)
const REFRESH_MS = 3000;
const VISIBLE = 5;
const SETTINGS_ID = '__settings';
const DOT = { waiting: '●', error: '●', active: '●', listening: '●', idle: '○', spawning: '◌' };

export default {
  data: {
    rows: [],
    sel: 0,
    status: '불러오는 중',
    hot: false,
    more: '',
    version: 'v' + VERSION,
  },

  onShow() {
    if (!getToken()) {
      wx.redirectTo({ url: '/pages/pair/index' });
      return;
    }
    this.load();
    this.stopTimer();
    this.timer = setInterval(() => this.load(), REFRESH_MS);
  },

  onHide() {
    this.stopTimer();
  },

  onUnload() {
    this.stopTimer();
  },

  stopTimer() {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = null;
    }
  },

  async load() {
    if (this.loading) return;
    this.loading = true;
    try {
      const data = await request('/api/sessions');
      const items = (data.sessions || []).slice(0, 30).map((s) => ({
        id: s.id,
        dot: DOT[s.state] || '○',
        hot: s.state === 'waiting',
        stateText: s.stateText,
        tool: s.state === 'active' || s.state === 'waiting' ? (s.tool || '') : '',
        meta: s.project + ' · ' + s.ago,
        title: s.title,
      }));
      items.push({ id: SETTINGS_ID, dot: '', hot: false, stateText: '설정', tool: '', meta: '', title: '알림 켜기·끄기' });
      this.items = items;
      let sel = this.selId ? items.findIndex((x) => x.id === this.selId) : 0;
      if (sel < 0) sel = 0;
      const waiting = items.filter((x) => x.hot).length;
      this.setData({
        hot: waiting > 0,
        status: waiting ? '승인 필요 ' + waiting : '세션 ' + (items.length - 1),
      });
      this.navSelect(sel);
    } catch (e) {
      if (e.status === 401) {
        wx.redirectTo({ url: '/pages/pair/index' });
        return;
      }
      this.setData({ status: e.message || '불러오기 실패' });
    } finally {
      this.loading = false;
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
    this.setData({ rows, sel, more: items.length > VISIBLE ? (sel + 1) + '/' + items.length : '' });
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
};
</script>

<page>
  <view class="page">
    <view class="head">
      <view class="brand"><text class="title">Alive</text><text class="ver">{{ version }}</text></view>
      <text class="status {{ hot ? 'hot' : '' }}">{{ status }}</text>
    </view>
    <view
      class="card {{ item.on ? 'on' : '' }}"
      ink:for="{{ rows }}"
      ink:key="id"
    >
      <view class="line1">
        <text class="st {{ item.hot ? 'hot' : '' }}">{{ item.dot }} {{ item.stateText }}</text>
        <text class="tool">{{ item.tool }}</text>
        <text class="meta">{{ item.meta }}</text>
      </view>
      <text class="ttl">{{ item.title }}</text>
    </view>
    <text class="more" ink:if="{{ more }}">{{ more }}</text>
  </view>
</page>

<style>
.page {
  width: 100%;
  height: 100%;
  padding: 8px 12px;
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
  padding-bottom: 4px;
  margin-bottom: 4px;
  border-bottom: 1px solid rgba(64, 255, 94, 0.25);
}
.title {
  font-size: 18px;
  font-weight: 500;
}
.brand {
  display: flex;
  flex-direction: row;
  align-items: baseline;
}
.ver {
  margin-left: 6px;
  font-size: 10px;
  color: rgba(64, 255, 94, 0.45);
}
.status {
  font-size: 12px;
  color: rgba(64, 255, 94, 0.6);
}
.status.hot {
  color: #40ff5e;
  font-weight: 500;
}
.card {
  display: flex;
  flex-direction: column;
  height: 52px;
  padding: 5px 10px;
  margin: 2px 0;
  box-sizing: border-box;
  border: 1px solid rgba(64, 255, 94, 0.22);
  border-radius: 8px;
}
.card.on {
  border: 2px solid #40ff5e;
  background-color: rgba(64, 255, 94, 0.12);
}
.line1 {
  display: flex;
  flex-direction: row;
  align-items: center;
  height: 16px;
}
.st {
  font-size: 12px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.75);
}
.st.hot {
  color: #40ff5e;
}
.tool {
  font-size: 11px;
  color: rgba(64, 255, 94, 0.55);
  margin-left: 6px;
}
.meta {
  flex: 1;
  font-size: 11px;
  color: rgba(64, 255, 94, 0.55);
  text-align: right;
  overflow: hidden;
  white-space: nowrap;
  text-overflow: ellipsis;
}
.ttl {
  font-size: 15px;
  font-weight: 500;
  margin-top: 4px;
  overflow: hidden;
  white-space: nowrap;
  text-overflow: ellipsis;
}
.more {
  font-size: 10px;
  color: rgba(64, 255, 94, 0.45);
  text-align: right;
}
</style>
