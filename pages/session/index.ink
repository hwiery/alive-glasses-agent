<script def>
{
  "navigationBarTitleText": "세션",
  "description": "세션의 터미널 화면(최근 200줄)을 스크롤해서 보고, 탭으로 메뉴를 열어 허용·거부·말로 답하기를 한다.",
  "schema": {
    "data": {
      "type": "object",
      "properties": {
        "sessionId": { "type": "string" }
      },
      "required": ["sessionId"]
    }
  }
}
</script>

<script setup>
import wx from 'wx';
import { request } from '../../lib/api.js';
import { listen } from '../../lib/voice.js';

// 보이는 동안만 2초마다 새로고침 (메뉴·말하기 중에는 멈춤)
const REFRESH_MS = 2000;
// 한 화면에 보이는 터미널 줄 수, 한 번 쓸 때 움직이는 줄 수
const VIEW_LINES = 15;
const STEP = 7;

function keepIndent(line) {
  const m = /^ +/.exec(line);
  return m ? ' '.repeat(m[0].length) + line.slice(m[0].length) : (line || ' ');
}

export default {
  data: {
    sessionId: '',
    title: '',
    sub: '',
    waiting: false,
    canReply: false,
    lines: [],
    pos: '',
    // view: 보기(쓸기=스크롤, 탭=메뉴) / menu / voice / confirm
    mode: 'view',
    voiceState: '',
    heard: '',
    notice: '',
    hint: '',
    actions: [],
    sel: 0,
  },

  onLoad(query) {
    const sessionId = (query && (query.sessionId || query.id)) || '';
    this.all = [];
    this.offset = 0; // 맨 아래에서 몇 줄 위인지 (0 = 맨 아래)
    this.setData({ sessionId });
  },

  onShow() {
    this.load();
    this.stopTimer();
    this.timer = setInterval(() => {
      if (this.data.mode === 'view') this.load();
    }, REFRESH_MS);
  },

  onHide() {
    this.cleanup();
  },

  onUnload() {
    this.cleanup();
  },

  stopTimer() {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = null;
    }
  },

  cleanup() {
    this.stopTimer();
    if (this.voice) {
      this.voice.cancel();
      this.voice = null;
    }
  },

  async load() {
    if (this.loading) return;
    if (!this.data.sessionId) {
      this.setData({ notice: '세션 정보가 없습니다' });
      return;
    }
    this.loading = true;
    try {
      const d = await request('/api/sessions/' + this.data.sessionId);
      const screen = d.glassScreen && d.glassScreen.length ? d.glassScreen : (d.glassText || '').split('\n');
      this.all = screen;
      this.setData({
        title: d.title || d.label,
        sub: d.project + ' · ' + d.stateText + (d.tool && d.state === 'waiting' ? ' · ' + d.tool : ''),
        waiting: d.state === 'waiting',
        canReply: d.canReply,
        notice: d.canReply ? '' : (d.viewOnlyReason || '입력할 터미널 없음') + ' · 보기만 가능',
      });
      this.render();
    } catch (e) {
      if (e.status === 401) {
        wx.redirectTo({ url: '/pages/pair/index' });
        return;
      }
      this.setData({ notice: e.message || '불러오기 실패' });
    } finally {
      this.loading = false;
    }
  },

  /** 스크롤 위치에 맞춰 보이는 줄과 아래 안내를 그린다 */
  render() {
    const all = this.all || [];
    const maxOffset = Math.max(0, all.length - VIEW_LINES);
    this.offset = Math.min(Math.max(0, this.offset), maxOffset);
    const end = all.length - this.offset;
    const start = Math.max(0, end - VIEW_LINES);
    const lines = all.slice(start, end).map((t, i) => ({ k: start + i, t: keepIndent(t) }));
    let hint;
    if (this.data.mode === 'view') {
      hint = this.data.waiting && this.data.canReply ? '승인 필요 · 탭하면 허용/거부' : '탭: 메뉴 · 쓸기: 스크롤';
    } else hint = '';
    this.setData({
      lines,
      pos: all.length > VIEW_LINES ? (this.offset ? '↑' + this.offset + '줄 위' : '맨 아래') : '',
      hint,
    });
  },

  openMenu() {
    let actions;
    if (this.data.canReply && this.data.waiting) {
      actions = [{ id: 'approve', label: '허용' }, { id: 'deny', label: '거부' }, { id: 'speak', label: '말하기' }, { id: 'close', label: '닫기' }];
    } else if (this.data.canReply) {
      actions = [{ id: 'speak', label: '말로 지시' }, { id: 'bottom', label: '맨 아래로' }, { id: 'close', label: '닫기' }];
    } else {
      actions = [{ id: 'bottom', label: '맨 아래로' }, { id: 'close', label: '닫기' }];
    }
    this.showActions('menu', actions);
  },

  showActions(mode, actions) {
    this.setData({ mode, sel: 0, actions: actions.map((a, i) => ({ ...a, on: i === 0 })) });
    this.render();
  },

  closeMenu() {
    this.setData({ mode: 'view', actions: [], sel: 0 });
    this.render();
  },

  moveSel(delta) {
    const n = this.data.actions.length;
    if (!n) return;
    const sel = (this.data.sel + delta + n) % n;
    this.setData({ sel, actions: this.data.actions.map((a, i) => ({ ...a, on: i === sel })) });
  },

  runAction() {
    const a = this.data.actions[this.data.sel];
    if (!a) return;
    if (a.id === 'approve') { this.closeMenu(); this.act('approve', {}, '허용했습니다'); }
    else if (a.id === 'deny') { this.closeMenu(); this.act('deny', {}, '거부했습니다'); }
    else if (a.id === 'speak') this.speak();
    else if (a.id === 'bottom') { this.offset = 0; this.closeMenu(); }
    else if (a.id === 'close') this.closeMenu();
    else if (a.id === 'send') this.sendHeard();
    else if (a.id === 'retry') this.speak();
    else if (a.id === 'cancel') this.cancelVoice();
  },

  onKeyUp(event) {
    const code = event && event.code;
    if (code !== 'ArrowUp' && code !== 'ArrowDown' && code !== 'Enter') return;
    if (event.preventDefault) event.preventDefault();
    const now = Date.now();
    if (code === 'Enter' && now - (this.lastEnter || 0) < 600) return;
    if (code === 'Enter') this.lastEnter = now;
    const mode = this.data.mode;
    if (mode === 'view') {
      if (code === 'Enter') this.openMenu();
      else {
        // 아래로 쓸기 = 최신 쪽, 위로 쓸기 = 이전 내용
        this.offset += code === 'ArrowUp' ? STEP : -STEP;
        this.render();
      }
    } else if (mode === 'voice') {
      // 듣는 중 탭 = 말 끝 (녹음이면 받아쓰기로 넘어감)
      if (code === 'Enter' && this.voice) this.voice.stop();
    } else {
      if (code === 'Enter') this.runAction();
      else this.moveSel(code === 'ArrowDown' ? 1 : -1);
    }
  },

  async act(path, body, doneText) {
    try {
      await request('/api/sessions/' + this.data.sessionId + '/' + path, { method: 'POST', body: body || {} });
      this.setData({ notice: doneText });
      this.offset = 0;
      setTimeout(() => this.load(), 800);
    } catch (e) {
      this.setData({ notice: '실패: ' + (e.message || '') });
    }
  },

  speak() {
    if (this.voice) this.voice.cancel();
    this.setData({ mode: 'voice', actions: [], heard: '', voiceState: '듣는 중 · 말한 뒤 탭', notice: '' });
    this.render();
    this.voice = listen({
      onState: (s) => {
        const text = s === 'recording' ? '녹음 중 · 말한 뒤 탭 (최대 8초)' : s === 'transcribing' ? 'Mac 에서 받아쓰는 중' : '듣는 중 · 말한 뒤 탭';
        this.setData({ voiceState: text });
      },
      onText: (text) => {
        this.voice = null;
        this.setData({ heard: text });
        this.showActions('confirm', [{ id: 'send', label: '보내기' }, { id: 'retry', label: '다시' }, { id: 'cancel', label: '취소' }]);
      },
      onError: (msg) => {
        this.voice = null;
        this.setData({ notice: msg });
        this.showActions('confirm', [{ id: 'retry', label: '다시' }, { id: 'cancel', label: '취소' }]);
      },
    });
  },

  async sendHeard() {
    const text = this.data.heard;
    if (!text) return;
    this.closeMenu();
    await this.act('reply', { text }, '보냈습니다: ' + text);
    this.setData({ heard: '' });
  },

  cancelVoice() {
    if (this.voice) {
      this.voice.cancel();
      this.voice = null;
    }
    this.setData({ heard: '', notice: '' });
    this.closeMenu();
  },
};
</script>

<page>
  <view class="page">
    <view class="head">
      <text class="title">{{ title }}</text>
      <view class="subrow">
        <text class="sub {{ waiting ? 'hot' : '' }}">{{ sub }}</text>
        <text class="pos">{{ pos }}</text>
      </view>
    </view>

    <view class="center" ink:if="{{ mode === 'voice' }}">
      <text class="big">🎤</text>
      <text class="vs">{{ voiceState }}</text>
    </view>
    <view class="heard" ink:elif="{{ mode === 'confirm' && heard }}">
      <text class="heard-label">이렇게 보낼까요?</text>
      <text class="heard-text">{{ heard }}</text>
    </view>
    <view class="term" ink:else>
      <text class="ln" ink:for="{{ lines }}" ink:key="k">{{ item.t }}</text>
    </view>

    <text class="notice" ink:if="{{ notice }}">{{ notice }}</text>

    <view class="actions" ink:if="{{ actions.length }}">
      <view
        class="act {{ item.on ? 'on' : '' }}"
        ink:for="{{ actions }}"
        ink:key="id"
      >
        <text>{{ item.label }}</text>
      </view>
    </view>
    <text class="hint {{ waiting ? 'hot' : '' }}" ink:elif="{{ hint }}">{{ hint }}</text>
  </view>
</page>

<style>
.page {
  width: 100%;
  height: 100%;
  padding: 6px 10px;
  box-sizing: border-box;
  background: #000000;
  color: #40ff5e;
  display: flex;
  flex-direction: column;
}
.head {
  display: flex;
  flex-direction: column;
  padding-bottom: 3px;
  margin-bottom: 3px;
  border-bottom: 1px solid rgba(64, 255, 94, 0.25);
}
.title {
  font-size: 15px;
  font-weight: 500;
  overflow: hidden;
  white-space: nowrap;
  text-overflow: ellipsis;
}
.subrow {
  display: flex;
  flex-direction: row;
  justify-content: space-between;
}
.sub {
  font-size: 11px;
  color: rgba(64, 255, 94, 0.6);
}
.sub.hot {
  color: #40ff5e;
  font-weight: 500;
}
.pos {
  font-size: 11px;
  color: rgba(64, 255, 94, 0.5);
}
.term {
  flex: 1;
  display: flex;
  flex-direction: column;
  justify-content: flex-end;
  overflow: hidden;
}
.ln {
  font-family: monospace;
  font-size: 11px;
  line-height: 14px;
  height: 14px;
  color: rgba(64, 255, 94, 0.85);
  overflow: hidden;
  white-space: nowrap;
  text-overflow: ellipsis;
}
.center {
  flex: 1;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
}
.big {
  font-size: 40px;
}
.vs {
  font-size: 15px;
  margin-top: 8px;
}
.heard {
  flex: 1;
  display: flex;
  flex-direction: column;
  justify-content: center;
  border: 1px solid rgba(64, 255, 94, 0.5);
  border-radius: 8px;
  padding: 8px 12px;
}
.heard-label {
  font-size: 11px;
  color: rgba(64, 255, 94, 0.6);
}
.heard-text {
  font-size: 17px;
}
.notice {
  font-size: 11px;
  color: rgba(64, 255, 94, 0.8);
  margin: 2px 0;
}
.hint {
  font-size: 11px;
  color: rgba(64, 255, 94, 0.55);
  text-align: center;
  margin-top: 3px;
}
.hint.hot {
  color: #40ff5e;
  font-weight: 500;
}
.actions {
  display: flex;
  flex-direction: row;
  margin-top: 4px;
}
.act {
  flex: 1;
  height: 34px;
  margin: 0 3px;
  border: 1px solid rgba(64, 255, 94, 0.3);
  border-radius: 8px;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 15px;
}
.act.on {
  border: 2px solid #40ff5e;
  background-color: rgba(64, 255, 94, 0.14);
}
</style>
