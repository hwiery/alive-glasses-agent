<script def>
{
  "navigationBarTitleText": "세션",
  "description": "시작 화면. 버전과 Mac 연결 상태를 잠깐 보여 주고 목록(또는 연결 화면)으로 넘어간다."
}
</script>

<script setup>
import wx from 'wx';
import { request, getToken, VERSION } from '../../lib/api.js';

const HOLD_MS = 1500;

export default {
  data: {
    version: 'v' + VERSION,
    status: 'Mac 연결 확인 중',
    failed: false,
  },

  onShow() {
    this.check();
  },

  onUnload() {
    if (this.timer) clearTimeout(this.timer);
  },

  async check() {
    if (this.timer) clearTimeout(this.timer);
    this.setData({ status: 'Mac 연결 확인 중', failed: false });
    if (!getToken()) {
      this.setData({ status: '처음 연결이 필요합니다' });
      this.timer = setTimeout(() => wx.redirectTo({ url: '/pages/pair/index' }), HOLD_MS);
      return;
    }
    try {
      const st = await request('/api/status', { timeout: 6000 });
      this.setData({ status: st.openAlive ? '연결됨' : 'Mac 은 연결됨 · open-alive 꺼짐' });
      this.timer = setTimeout(() => wx.redirectTo({ url: '/pages/index/index' }), HOLD_MS);
    } catch (e) {
      if (e.status === 401) {
        this.setData({ status: '연결이 해제되었습니다 · 다시 연결' });
        this.timer = setTimeout(() => wx.redirectTo({ url: '/pages/pair/index' }), HOLD_MS);
        return;
      }
      this.setData({ status: (e.message || 'Mac 에 연결할 수 없음') + ' · 탭하면 다시 시도', failed: true });
    }
  },

  onKeyUp(event) {
    if (event && event.code === 'Enter') {
      if (event.preventDefault) event.preventDefault();
      this.check();
    }
  },
};
</script>

<page>
  <view class="page">
    <text class="name">Open Alive</text>
    <text class="ver">{{ version }}</text>
    <text class="sub">Claude Code 세션 · open-alive</text>
    <text class="status {{ failed ? 'bad' : '' }}">{{ status }}</text>
  </view>
</page>

<style>
.page {
  width: 100%;
  height: 100%;
  background: #000000;
  color: #40ff5e;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
}
.name {
  font-size: 34px;
  font-weight: 500;
}
.ver {
  font-size: 22px;
  margin-top: 2px;
}
.sub {
  font-size: 12px;
  color: rgba(64, 255, 94, 0.6);
  margin-top: 10px;
}
.status {
  font-size: 14px;
  margin-top: 18px;
  color: rgba(64, 255, 94, 0.85);
}
.status.bad {
  color: #40ff5e;
  font-weight: 500;
}
</style>
