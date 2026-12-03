<script def>
{
  "navigationBarTitleText": "세션",
  "description": "모바일 open-alive 처럼 세션의 터미널 화면을 보여 주고, 허용·거부·말로 답하기를 한다.",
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
import { navKeyDown, navKeyUp } from '../../lib/nav.js';

// 보이는 동안만 2초마다 새로고침 (말하는 중에는 멈춤)
const REFRESH_MS = 2000;

const ACTIONS = {
  waiting: [
    { id: 'approve', label: '허용' },
    { id: 'deny', label: '거부' },
    { id: 'speak', label: '말하기' },
  ],
  reply: [
    { id: 'speak', label: '말로 지시' },
  ],
  view: [],
  confirm: [
    { id: 'send', label: '보내기' },
    { id: 'retry', label: '다시' },
    { id: 'cancel', label: '취소' },
  ],
  listening: [
    { id: 'cancel', label: '그만 듣기' },
  ],
};

// 앞 공백이 접히지 않게 줄바꿈 없는 공백으로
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
    lines: [],
    canReply: false,
    voice: 'idle',
    heard: '',
    notice: '',
    actions: [],
    sel: 0,
  },

  onLoad(query) {
    const sessionId = (query && (query.sessionId || query.id)) || '';
    this.setData({ sessionId });
  },

  onShow() {
    this.load();
    this.stopTimer();
    this.timer = setInterval(() => {
      if (this.data.voice === 'idle') this.load();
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
    if (this.recognition) {
      try { this.recognition.abort(); } catch (e) { /* 이미 끝남 */ }
      this.recognition = null;
    }
  },

  refreshActions() {
    let key;
    if (this.data.voice === 'confirm') key = 'confirm';
    else if (this.data.voice === 'listening') key = 'listening';
    else if (this.data.canReply && this.data.waiting) key = 'waiting';
    else if (this.data.canReply) key = 'reply';
    else key = 'view';
    const actions = ACTIONS[key];
    const sel = key === this.actionKey ? Math.min(this.data.sel, Math.max(0, actions.length - 1)) : 0;
    this.actionKey = key;
    this.setData({ actions: actions.map((a, i) => ({ ...a, on: i === sel })), sel });
  },

  async load() {
    if (this.loading) return;
    if (!this.data.sessionId) {
      this.setData({ notice: '세션 정보가 없습니다' });
      this.refreshActions();
      return;
    }
    this.loading = true;
    try {
      const d = await request('/api/sessions/' + this.data.sessionId);
      const screen = d.glassScreen && d.glassScreen.length ? d.glassScreen : (d.glassText || '').split('\n');
      this.setData({
        title: d.title || d.label,
        sub: d.project + ' · ' + d.stateText + (d.tool && d.state === 'waiting' ? ' · ' + d.tool : ''),
        waiting: d.state === 'waiting',
        lines: screen.map((t, i) => ({ k: i, t: keepIndent(t) })),
        canReply: d.canReply,
        notice: d.canReply ? '' : (d.tab === 'dormant' ? '터미널이 꺼져 있음 · 보기만 가능' : '대시보드 밖 세션 · 보기만 가능'),
      });
    } catch (e) {
      if (e.status === 401) {
        wx.redirectTo({ url: '/pages/pair/index' });
        return;
      }
      this.setData({ notice: e.message || '불러오기 실패' });
    } finally {
      this.loading = false;
    }
    this.refreshActions();
  },

  navCount() {
    return this.data.actions.length;
  },

  navSelect(sel) {
    this.setData({ sel, actions: this.data.actions.map((a, i) => ({ ...a, on: i === sel })) });
  },

  navActivate(i) {
    const a = this.data.actions[i];
    if (!a) return;
    if (a.id === 'approve') this.act('approve', {}, '허용했습니다');
    else if (a.id === 'deny') this.act('deny', {}, '거부했습니다');
    else if (a.id === 'speak') this.speak();
    else if (a.id === 'send') this.sendHeard();
    else if (a.id === 'retry') this.retry();
    else if (a.id === 'cancel') this.cancelVoice();
  },

  onKeyDown(event) {
    navKeyDown(this, event);
  },

  onKeyUp(event) {
    navKeyUp(this, event);
  },

  async act(path, body, doneText) {
    try {
      await request('/api/sessions/' + this.data.sessionId + '/' + path, { method: 'POST', body: body || {} });
      this.setData({ notice: doneText });
      setTimeout(() => this.load(), 800);
    } catch (e) {
      this.setData({ notice: '실패: ' + (e.message || '') });
    }
  },

  speak() {
    if (typeof SpeechRecognition === 'undefined') {
      this.setData({ notice: '이 기기는 음성 인식을 지원하지 않습니다' });
      return;
    }
    let r;
    try {
      r = new SpeechRecognition();
      r.lang = 'ko-KR';
      r.interimResults = false;
      r.maxAlternatives = 1;
    } catch (e) {
      this.setData({ notice: '음성 인식 시작 실패' });
      return;
    }
    this.recognition = r;
    this.setData({ voice: 'listening', heard: '', notice: '말씀하세요' });
    this.refreshActions();
    r.onresult = (event) => {
      const res = event.results && event.results[event.resultIndex];
      const transcript = res && res[0] ? String(res[0].transcript || '').trim() : '';
      if (transcript) {
        this.setData({ voice: 'confirm', heard: transcript, notice: '' });
        this.refreshActions();
      }
    };
    r.onerror = (event) => {
      this.setData({ voice: 'idle', notice: '음성 인식 오류: ' + (event.error || '') });
      this.refreshActions();
    };
    r.onend = () => {
      this.recognition = null;
      if (this.data.voice === 'listening') {
        this.setData({ voice: 'idle', notice: '알아듣지 못했습니다' });
        this.refreshActions();
      }
    };
    try {
      r.start();
    } catch (e) {
      this.setData({ voice: 'idle', notice: '마이크를 열 수 없습니다' });
      this.refreshActions();
    }
  },

  async sendHeard() {
    const text = this.data.heard;
    if (!text) return;
    this.setData({ voice: 'sending' });
    await this.act('reply', { text }, '보냈습니다');
    this.setData({ voice: 'idle', heard: '' });
    this.refreshActions();
  },

  retry() {
    this.setData({ voice: 'idle', heard: '' });
    this.speak();
  },

  cancelVoice() {
    if (this.recognition) {
      try { this.recognition.abort(); } catch (e) { /* 무시 */ }
    }
    this.setData({ voice: 'idle', heard: '', notice: '' });
    this.refreshActions();
  },
};
</script>

<page>
  <view class="page">
    <view class="head">
      <text class="title">{{ title }}</text>
      <text class="sub {{ waiting ? 'hot' : '' }}">{{ sub }}</text>
    </view>

    <view class="heard" ink:if="{{ voice === 'confirm' || voice === 'sending' }}">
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
.sub {
  font-size: 11px;
  color: rgba(64, 255, 94, 0.6);
}
.sub.hot {
  color: #40ff5e;
  font-weight: 500;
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
.notice {
  font-size: 11px;
  color: rgba(64, 255, 94, 0.7);
  margin: 2px 0;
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
