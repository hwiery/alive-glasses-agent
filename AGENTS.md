# Alive

## Identity
- **Name**: Open Alive
- **Version**: 0.1.0
- **Description**: open-alive 로 돌아가는 Claude Code 세션을 글래스에서 보고, 승인하고, 말로 답한다.

## Capabilities
- **Permissions**:
  - microphone (말로 답하기)
  - network (사용자 Mac 의 alive-glasses 브리지, Tailscale 사설망)
- **Skills**:
  - speech-recognition

## 동작
- 세션 목록: 응답이 필요한 세션이 맨 위. 템플 스와이프로 이동, 탭으로 열기.
- 세션 화면: 마지막 답변 또는 승인 대기 중인 작업을 보여 준다. 허용 / 거부 / 말하기.
- 알림: 브리지가 Rokid Cloud 알림으로 `pages/session/index` 를 `sessionId` 와 함께 연다.
- 연결: 처음 한 번 6자리 코드를 띄우고, 사용자가 폰 페이지에서 승인하면 기기 토큰을 받는다. 패키지에는 토큰이 없다.
