// 기억 포커 — 2인 온라인 대전 중계 서버
// (기억의 만찬 중계 서버와 같은 프로토콜에 '빠른 대전' 대기열을 더했다)
//
// 프로토콜 (JSON over WebSocket)
//   클라이언트 → 서버
//     {"type":"create"}                      방 생성
//     {"type":"join","code":"ABC123"}        방 입장
//     {"type":"queue","app":"memory_poker"}  빠른 대전: 같은 app으로 기다리는 사람과 바로 짝짓기
//     {"type":"move","move":{...}}           상대에게 그대로 전달 (서버는 내용을 해석하지 않음)
//   서버 → 클라이언트
//     {"type":"room","code":"ABC123","player":0}   방 생성 완료 (방장 = 0)
//     {"type":"joined","player":1}                 입장 완료
//     {"type":"queued"}                            빠른 대전 대기 중
//     {"type":"start","first":0|1,"player":0|1,"host":true|false}
//                                                  대전 시작. host = 판을 정하는 쪽(방장 / 먼저 기다린 쪽)
//     {"type":"move","move":{...}}                 상대의 메시지
//     {"type":"left"}                              상대 퇴장
//     {"type":"error","message":"..."}             오류

const http = require('http');
const { WebSocketServer } = require('ws');

const PORT = process.env.PORT || 8080;
// 헷갈리기 쉬운 문자(0/O, 1/I)를 뺀 코드 알파벳
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const CODE_LENGTH = 6;

/** code → { sockets: [player0, player1|null], started: boolean } */
const rooms = new Map();
/** app → 빠른 대전을 기다리는 소켓 (앱마다 한 명) */
const waiting = new Map();

function generateCode() {
  let code;
  do {
    code = Array.from({ length: CODE_LENGTH }, () =>
      CODE_ALPHABET[Math.floor(Math.random() * CODE_ALPHABET.length)]
    ).join('');
  } while (rooms.has(code));
  return code;
}

function send(ws, message) {
  if (ws && ws.readyState === ws.OPEN) ws.send(JSON.stringify(message));
}

function opponentOf(room, ws) {
  return room.sockets[0] === ws ? room.sockets[1] : room.sockets[0];
}

function startRoom(room) {
  // 선(先)은 랜덤 배정
  const first = Math.random() < 0.5 ? 0 : 1;
  room.started = true;
  room.sockets.forEach((s, player) => send(s, { type: 'start', first, player, host: player === 0 }));
}

function leaveQueue(ws) {
  if (ws.queuedApp && waiting.get(ws.queuedApp) === ws) waiting.delete(ws.queuedApp);
  ws.queuedApp = null;
}

const httpServer = http.createServer((req, res) => {
  if (req.url === '/robots.txt') {
    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('User-agent: *\nAllow: /\n');
    return;
  }
  res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
  res.end('기억 포커 중계 서버 동작 중\n');
});
const wss = new WebSocketServer({ server: httpServer });

wss.on('connection', (ws) => {
  ws.roomCode = null;
  ws.queuedApp = null;
  ws.isAlive = true;
  ws.on('pong', () => { ws.isAlive = true; });

  ws.on('message', (raw) => {
    let msg;
    try {
      msg = JSON.parse(raw.toString());
    } catch {
      return send(ws, { type: 'error', message: '잘못된 메시지 형식입니다.' });
    }

    switch (msg.type) {
      case 'create': {
        if (ws.roomCode || ws.queuedApp) return send(ws, { type: 'error', message: '이미 방에 있습니다.' });
        const code = generateCode();
        rooms.set(code, { sockets: [ws, null], started: false });
        ws.roomCode = code;
        send(ws, { type: 'room', code, player: 0 });
        break;
      }

      case 'join': {
        if (ws.roomCode || ws.queuedApp) return send(ws, { type: 'error', message: '이미 방에 있습니다.' });
        const code = String(msg.code || '').toUpperCase().trim();
        const room = rooms.get(code);
        if (!room) return send(ws, { type: 'error', message: '존재하지 않는 방 코드입니다.' });
        if (room.sockets[1]) return send(ws, { type: 'error', message: '방이 가득 찼습니다.' });
        room.sockets[1] = ws;
        ws.roomCode = code;
        send(ws, { type: 'joined', player: 1 });
        startRoom(room);
        break;
      }

      case 'queue': {
        if (ws.roomCode || ws.queuedApp) return send(ws, { type: 'error', message: '이미 방에 있습니다.' });
        const app = String(msg.app || 'default').slice(0, 40);
        const other = waiting.get(app);
        if (other && other !== ws && other.readyState === other.OPEN) {
          // 먼저 기다린 사람이 방장(판을 정하는 쪽)
          waiting.delete(app);
          other.queuedApp = null;
          const code = generateCode();
          const room = { sockets: [other, ws], started: false };
          rooms.set(code, room);
          other.roomCode = code;
          ws.roomCode = code;
          startRoom(room);
        } else {
          waiting.set(app, ws);
          ws.queuedApp = app;
          send(ws, { type: 'queued' });
        }
        break;
      }

      case 'move': {
        const room = rooms.get(ws.roomCode);
        if (!room || !room.started) {
          return send(ws, { type: 'error', message: '대국이 시작되지 않았습니다.' });
        }
        send(opponentOf(room, ws), { type: 'move', move: msg.move });
        break;
      }

      default:
        send(ws, { type: 'error', message: `알 수 없는 메시지: ${msg.type}` });
    }
  });

  ws.on('close', () => {
    leaveQueue(ws);
    const room = rooms.get(ws.roomCode);
    if (!room) return;
    send(opponentOf(room, ws), { type: 'left' });
    rooms.delete(ws.roomCode);
  });
});

// 30초마다 ping — 응답 없는(끊긴) 연결을 정리해 상대에게 퇴장을 빨리 알린다
setInterval(() => {
  wss.clients.forEach((ws) => {
    if (!ws.isAlive) return ws.terminate();
    ws.isAlive = false;
    ws.ping();
  });
}, 30000);

httpServer.listen(PORT, () => {
  console.log(`기억 포커 중계 서버 실행 중 — ws://0.0.0.0:${PORT}`);
});
