<script def>
{
  "navigationBarTitleText": "연결",
  "description": "처음 한 번, Mac 브리지와 연결한다. 6자리 코드를 폰 페이지에서 승인하면 끝난다."
}
</script>

<script setup>
import wx from 'wx';
import { request, setToken, VERSION } from '../../lib/api.js';

const POLL_MS = 3000;

export default {
  data: {
    code: '',
    message: '연결 코드를 받는 중',
    version: 'v' + VERSION,
  },

  onShow() {
    // 화면이 꺼졌다 켜져도 같은 코드로 계속 확인한다 (새 코드를 만들면 승인한 코드가 버려진다)
    if (this.pairId && this.data.code) {
      this.poll();
      this.stop();
      this.timer = setInterval(() => this.poll(), POLL_MS);
      return;
    }
    this.begin();
  },

  onHide() {
    this.stop();
  },

  onUnload() {
    this.stop();
  },

  stop() {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = null;
    }
  },

  async begin() {
    this.stop();
    try {
      const r = await request('/pair/start', { method: 'POST', auth: false });
      this.pairId = r.pairId;
      this.setData({ code: r.code, message: '폰의 Alive 글래스 페이지 > 설정 > 글래스 연결에 입력하세요' });
      this.timer = setInterval(() => this.poll(), POLL_MS);
    } catch (e) {
      this.setData({ code: '', message: (e.message || '연결 실패') + ' · 탭하면 다시 시도' });
    }
  },

  onKeyUp(event) {
    // 연결 화면에서는 탭(Enter)하면 새 코드를 받는다. 닿는 순간 신호(GlobalHook)는 무시
    if (event && event.code === 'Enter') {
      if (event.preventDefault) event.preventDefault();
      this.begin();
    }
  },

  async poll() {
    try {
      const r = await request('/pair/poll?pairId=' + encodeURIComponent(this.pairId), { auth: false });
      if (r.status === 'ok' && r.token) {
        this.stop();
        setToken(r.token);
        this.setData({ message: '연결되었습니다' });
        setTimeout(() => wx.redirectTo({ url: '/pages/index/index' }), 800);
      } else if (r.status === 'expired') {
        this.begin();
      }
    } catch (e) {
      this.setData({ message: (e.message || '확인 실패') });
    }
  },
};
</script>

<page>
  <view class="page">
    <text class="title">Alive 연결 {{ version }}</text>
    <text class="code">{{ code }}</text>
    <text class="msg">{{ message }}</text>
    <button class="act"><text>새 코드</text></button>
  </view>
</page>

<style>
.page {
  width: 100%;
  min-height: 100%;
  padding: 16px;
  box-sizing: border-box;
  background: #000000;
  color: #40ff5e;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
}
.title {
  font-size: 16px;
  margin-bottom: 8px;
}
.code {
  font-size: 40px;
  font-weight: 500;
  letter-spacing: 0.2em;
  margin-bottom: 8px;
}
.msg {
  font-size: 13px;
  color: rgba(64, 255, 94, 0.75);
  text-align: center;
  margin-bottom: 12px;
}
.act {
  min-height: 36px;
  padding: 0 16px;
  border: 1px solid rgba(64, 255, 94, 0.4);
  border-radius: 6px;
  background: #000000;
  color: #40ff5e;
}
.act:focus {
  border: 2px solid #40ff5e;
}
</style>
