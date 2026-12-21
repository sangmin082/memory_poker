// 중계 서버 통합 테스트: 방 코드, 빠른 대전 짝짓기, 중계, 퇴장 알림
const { spawn } = require('child_process');
const WebSocket = require('ws');

const PORT = 8183;
const URL = `ws://127.0.0.1:${PORT}`;

function connect() {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(URL);
    ws.inbox = [];
    ws.waiters = [];
    ws.on('message', (raw) => {
      const msg = JSON.parse(raw.toString());
      const waiter = ws.waiters.shift();
      if (waiter) waiter(msg);
      else ws.inbox.push(msg);
    });
    ws.next = () =>
      new Promise((res, rej) => {
        if (ws.inbox.length) return res(ws.inbox.shift());
        ws.waiters.push(res);
        setTimeout(() => rej(new Error('메시지 수신 타임아웃')), 3000);
      });
    ws.sendJSON = (m) => ws.send(JSON.stringify(m));
    ws.on('open', () => resolve(ws));
    ws.on('error', reject);
  });
}

function assert(cond, label) {
  if (!cond) throw new Error(`실패: ${label}`);
  console.log(`  ✓ ${label}`);
}

const pause = (ms) => new Promise((r) => setTimeout(r, ms));

async function main() {
  const server = spawn('node', ['index.js'], { cwd: __dirname, env: { ...process.env, PORT }, stdio: 'inherit' });
  await pause(600);
  try {
    console.log('방 코드');
    const host = await connect();
    host.sendJSON({ type: 'create' });
    const room = await host.next();
    assert(room.type === 'room' && room.code.length === 6, '방 생성');
    const guest = await connect();
    guest.sendJSON({ type: 'join', code: room.code.toLowerCase() });
    assert((await guest.next()).type === 'joined', '소문자 코드로 입장');
    const hs = await host.next();
    const gs = await guest.next();
    assert(hs.type === 'start' && gs.type === 'start' && hs.first === gs.first, '양쪽 시작, 같은 선');
    assert(hs.host === true && gs.host === false, '방장은 host');
    guest.sendJSON({ type: 'move', move: { kind: 'hello', app: 'memory_poker' } });
    const relayed = await host.next();
    assert(relayed.type === 'move' && relayed.move.app === 'memory_poker', '메시지 중계');
    guest.close();
    assert((await host.next()).type === 'left', '상대 퇴장 알림');
    host.close();

    console.log('빠른 대전');
    const a = await connect();
    a.sendJSON({ type: 'queue', app: 'memory_poker' });
    assert((await a.next()).type === 'queued', '첫 사람은 대기');

    // 다른 앱으로 기다리는 사람과는 짝짓지 않는다
    const other = await connect();
    other.sendJSON({ type: 'queue', app: 'feast_of_memory' });
    assert((await other.next()).type === 'queued', '다른 앱은 따로 대기');

    const b = await connect();
    b.sendJSON({ type: 'queue', app: 'memory_poker' });
    const as = await a.next();
    const bs = await b.next();
    assert(as.type === 'start' && bs.type === 'start', '두 번째 사람이 오면 바로 시작');
    assert(as.host === true && bs.host === false, '먼저 기다린 사람이 host');
    assert(as.player === 0 && bs.player === 1 && as.first === bs.first, '자리와 선이 맞음');
    b.sendJSON({ type: 'move', move: { kind: 'ready', round: 0 } });
    assert((await a.next()).move.kind === 'ready', '짝지은 뒤 중계');
    a.close();
    assert((await b.next()).type === 'left', '짝지은 상대 퇴장 알림');
    b.close();
    other.close();

    console.log('대기 취소');
    const c = await connect();
    c.sendJSON({ type: 'queue', app: 'memory_poker' });
    await c.next();
    c.close();
    await pause(200);
    const d = await connect();
    d.sendJSON({ type: 'queue', app: 'memory_poker' });
    assert((await d.next()).type === 'queued', '나간 사람과는 짝짓지 않음');
    d.sendJSON({ type: 'create' });
    assert((await d.next()).type === 'error', '대기 중에는 방을 만들 수 없음');
    d.close();

    console.log('오류');
    const e = await connect();
    e.sendJSON({ type: 'join', code: 'ZZZZZZ' });
    const err = await e.next();
    assert(err.type === 'error' && err.message.includes('존재하지 않는'), '없는 방 코드');
    e.close();

    console.log('\n모든 테스트 통과');
  } finally {
    server.kill();
  }
}

main().catch((err) => {
  console.error(err.message);
  process.exit(1);
});
