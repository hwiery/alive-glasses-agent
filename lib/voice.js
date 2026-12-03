// 말로 입력하기.
// 1) 글래스 자체 음성 인식(SpeechRecognition, ko-KR)을 먼저 쓴다.
// 2) 오류가 나면 자동으로 녹음(MediaRecorder) → Mac 으로 보내 받아쓰기(whisper)로 바꾼다.
//    한 번 실패하면 다음부터는 바로 녹음 방식을 쓴다.
// 모든 단계와 오류는 Mac 브리지 로그에 남긴다(원인 확인용).
import { request, uploadAudio, getToken } from './api.js';

const MODE_KEY = 'alive.sttMode';
const MAX_RECORD_MS = 8000;

function report(code) {
  if (!getToken()) return;
  request('/api/debug/key', { method: 'POST', body: { kind: 'voice', code: String(code).slice(0, 60) }, timeout: 3000 }).catch(() => {});
}

function getMode() {
  try { return localStorage.getItem(MODE_KEY) || 'glasses'; } catch (e) { return 'glasses'; }
}
function setMode(m) {
  try { localStorage.setItem(MODE_KEY, m); } catch (e) { /* 무시 */ }
}

/**
 * 듣기 시작. cb.onState('listening'|'recording'|'transcribing'), cb.onText(text), cb.onError(message)
 * 반환값의 stop() 은 녹음 중이면 녹음을 끝내고 받아쓰기로 넘어간다. cancel() 은 모두 취소.
 */
export function listen(cb) {
  let cancelled = false;
  let recognition = null;
  let recorder = null;
  let stream = null;
  let timer = null;

  const releaseMic = () => {
    if (timer) { clearTimeout(timer); timer = null; }
    if (stream) {
      try { stream.getTracks().forEach((t) => t.stop()); } catch (e) { /* 무시 */ }
      stream = null;
    }
  };

  async function record(reason) {
    if (cancelled) return;
    report('record-start' + (reason ? ' after ' + reason : ''));
    if (typeof MediaRecorder === 'undefined' || !navigator.mediaDevices) {
      report('record-unsupported');
      cb.onError('이 기기는 녹음을 지원하지 않습니다');
      return;
    }
    try {
      stream = await navigator.mediaDevices.getUserMedia({ audio: { captureSource: 'microphone', microphoneMode: 'wearer' } });
    } catch (e) {
      try { stream = await navigator.mediaDevices.getUserMedia({ audio: true }); } catch (e2) {
        report('mic-error ' + ((e2 && (e2.name || e2.message)) || ''));
        cb.onError('마이크를 열 수 없습니다 (' + ((e2 && (e2.name || e2.message)) || '') + ')');
        return;
      }
    }
    if (cancelled) { releaseMic(); return; }
    const mimeType = MediaRecorder.isTypeSupported('audio/wav') ? 'audio/wav' : 'audio/ogg;codecs=opus';
    const chunks = [];
    try {
      recorder = new MediaRecorder(stream, { mimeType });
    } catch (e) {
      releaseMic();
      report('recorder-error ' + (e && e.message));
      cb.onError('녹음을 시작할 수 없습니다');
      return;
    }
    recorder.ondataavailable = (ev) => { if (ev.data && ev.data.size) chunks.push(ev.data); };
    recorder.onerror = (ev) => { report('recorder-onerror ' + ((ev && ev.error && ev.error.name) || '')); };
    recorder.onstop = async () => {
      releaseMic();
      if (cancelled) return;
      const blob = new Blob(chunks, { type: mimeType });
      report('record-stop ' + blob.size + 'B');
      if (!blob.size) { cb.onError('녹음이 비어 있습니다'); return; }
      cb.onState('transcribing');
      try {
        const text = await uploadAudio(blob, mimeType);
        if (cancelled) return;
        if (text) cb.onText(text);
        else cb.onError('알아듣지 못했습니다');
      } catch (e) {
        report('upload-error ' + (e && e.message));
        cb.onError('받아쓰기 실패: ' + ((e && e.message) || ''));
      }
    };
    try {
      recorder.start();
    } catch (e) {
      releaseMic();
      report('recorder-start-error ' + (e && e.message));
      cb.onError('녹음을 시작할 수 없습니다');
      return;
    }
    cb.onState('recording');
    timer = setTimeout(() => { try { if (recorder && recorder.state === 'recording') recorder.stop(); } catch (e) { /* 무시 */ } }, MAX_RECORD_MS);
  }

  function viaGlasses() {
    if (typeof SpeechRecognition === 'undefined') { record('no-asr'); return; }
    let got = false;
    try {
      recognition = new SpeechRecognition();
      recognition.lang = 'ko-KR';
      recognition.interimResults = false;
      recognition.maxAlternatives = 1;
    } catch (e) {
      report('asr-create-error');
      setMode('mac');
      record('asr-create-error');
      return;
    }
    recognition.onresult = (event) => {
      const res = event.results && event.results[event.resultIndex];
      const text = res && res[0] ? String(res[0].transcript || '').trim() : '';
      report('asr-result ' + (text ? text.length + '자' : '빈 결과'));
      if (text && !cancelled) { got = true; cb.onText(text); }
    };
    recognition.onerror = (event) => {
      const code = (event && (event.error || event.message)) || 'unknown';
      report('asr-error ' + code);
      recognition = null;
      if (cancelled || got) return;
      // 말을 안 한 경우(no-speech)는 녹음으로 넘기지 않고 다시 시도하게 둔다
      if (code === 'no-speech' || code === 'aborted') { cb.onError('말소리가 없었습니다 · 다시 시도'); return; }
      setMode('mac');
      record('asr-' + code);
    };
    recognition.onend = () => {
      if (!got && recognition && !cancelled) { report('asr-end-empty'); cb.onError('알아듣지 못했습니다'); }
      recognition = null;
    };
    try {
      recognition.start();
      report('asr-start');
      cb.onState('listening');
    } catch (e) {
      report('asr-start-error ' + ((e && (e.name || e.message)) || ''));
      recognition = null;
      setMode('mac');
      record('asr-start-error');
    }
  }

  if (getMode() === 'mac') record('mode-mac');
  else viaGlasses();

  return {
    stop() {
      if (recorder && recorder.state === 'recording') { try { recorder.stop(); } catch (e) { /* 무시 */ } }
      else if (recognition) { try { recognition.stop(); } catch (e) { /* 무시 */ } }
    },
    cancel() {
      cancelled = true;
      if (recognition) { try { recognition.abort(); } catch (e) { /* 무시 */ } recognition = null; }
      if (recorder && recorder.state === 'recording') { try { recorder.stop(); } catch (e) { /* 무시 */ } }
      releaseMic();
    },
  };
}

/** 설정에서 받아쓰기 방식을 바꿀 때 */
export function sttMode() { return getMode(); }
export function setSttMode(m) { setMode(m === 'mac' ? 'mac' : 'glasses'); }
