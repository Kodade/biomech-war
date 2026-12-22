'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const { createMatchmakerServer } = require('./server.js');

globalThis.crypto ??= require('node:crypto').webcrypto; // Node 18

function mockKV() {
  const entries = new Map();
  return {
    get: key => entries.get(key)?.value ?? null,
    put: (key, value, { metadata }) => entries.set(key, { value, metadata }),
    delete: key => entries.delete(key),
    list: () => ({ keys: [...entries.values()], list_complete: true }),
  };
}

async function contract(send, quotaMap) {
  const originalNow = Date.now;
  let now = Date.now();
  Date.now = () => now;

  async function request(status, method, path, body, headers = {}) {
    const response = await send(path, {
      method, duplex: 'half',
      headers: { 'X-Forwarded-For': '192.0.2.1', ...headers },
      body: body instanceof ReadableStream ? body : JSON.stringify(body),
    });
    assert.equal(response.status, status, method + ' ' + path);
    assert.equal(response.headers.get('access-control-allow-origin'), '*');
    if (status === 204) return response.headers;
    if (status === 429) assert.equal(response.headers.get('retry-after'), '60');
    return response.json();
  }

  try {
    const health = await request(200, 'GET', '/health');
    assert.equal(health.ok, true);
    assert.equal(health.public_rooms, 0);
    const cors = await request(204, 'OPTIONS', '/rooms');
    assert.match(cors.get('access-control-allow-headers'), /Authorization.*X-Host-Token/i);
    assert.match(cors.get('access-control-allow-methods'), /PUT.*DELETE/i);

    const path = '/rooms/s7-test';
    const room = await request(201, 'POST', '/rooms', { code: 'S7-TEST', public: true });
    assert.match(room.host_token, /^[a-f0-9]{48}$/);
    const lookup = await request(200, 'GET', path);
    assert.equal(lookup.code, 'S7-TEST');
    assert.equal(lookup.host_token, undefined);
    await request(409, 'POST', '/rooms', { code: 's7-test' });
    for (const [method, url] of [['POST', path + '/heartbeat'], ['PUT', path], ['DELETE', path]]) {
      await request(401, method, url);
      await request(403, method, url, undefined, { 'X-Host-Token': 'wrong' });
    }

    const token = { 'X-Host-Token': room.host_token };
    now += 1000;
    const beat = await request(200, 'POST', path + '/heartbeat', { players: 3 },
      { Authorization: 'Bearer ' + room.host_token });
    assert.equal(beat.expires_in, 1800);
    assert.ok(beat.updated_at > room.updated_at);
    assert.equal(beat.host_token, undefined);
    await request(200, 'PUT', path, { state: 'playing' }, token);
    const updated = await request(200, 'GET', path);
    assert.equal(updated.players, 3);
    assert.equal(updated.state, 'playing');
    const { rooms } = await request(200, 'GET', '/rooms');
    assert.equal(rooms[0].code, room.code);
    assert.equal(rooms[0].host_token, undefined);
    await request(200, 'DELETE', path, undefined, token);
    await request(404, 'GET', path);

    const oversized = { name: 'x'.repeat(16384) };
    await request(413, 'POST', '/rooms', oversized, {
      'Content-Length': String(Buffer.byteLength(JSON.stringify(oversized))),
    });
    // Exactly 16 KiB is valid. A further byte must stop the Worker before EOF.
    const bytes = Buffer.from('{}' + ' '.repeat(16382));
    await request(201, 'POST', '/rooms', new ReadableStream({
      start(controller) { controller.enqueue(bytes); controller.close(); },
    }));
    let cancelled = false;
    await request(413, 'POST', '/rooms', new ReadableStream({
      start(controller) {
        controller.enqueue(bytes);
        controller.enqueue(Buffer.from(' '));
        if (!quotaMap) controller.close(); // HTTP client finishes its chunked upload.
      },
      pull() { assert.fail('Worker read past the byte limit'); },
      cancel() { cancelled = true; },
    }, { highWaterMark: 0 }));
    if (quotaMap) assert.ok(cancelled);

    const ip = { 'X-Forwarded-For': '192.0.2.2' };
    for (let i = 0; i < 10; i++) await request(201, 'POST', '/rooms', {}, ip);
    await request(429, 'POST', '/rooms', {}, ip);
    await request(201, 'POST', '/rooms', {});
    now += 60000;
    await request(201, 'POST', '/rooms', {});
    // A retry alone would also pass if stale addresses were never swept.
    if (quotaMap) assert.equal(quotaMap.has(ip['X-Forwarded-For']), false);
    await request(201, 'POST', '/rooms', {}, ip);
  } finally {
    Date.now = originalNow;
  }
}

async function videoContract(worker, file) {
  const url = 'https://relay.test/media/' + file;
  // Simulate an assets binding that ignores Range and omits Content-Length.
  const ASSETS = {
    async fetch(request) {
      const body = new ReadableStream({
        start(controller) {
          for (const part of ['abc', 'def', 'ghij']) controller.enqueue(Buffer.from(part));
          controller.close();
        },
      });
      return new Response(request.method === 'HEAD' ? null : body, {
        headers: { 'Content-Type': 'video/mp4', 'X-Video-Bytes': '10', ETag: '"current"' },
      });
    },
  };
  const send = (headers, method = 'GET') => worker.fetch(new Request(url, { method, headers }), { ASSETS });
  for (const [range, expected, contentRange] of [
    ['bytes=0-1', 'ab', '0-1'],
    ['bytes=2-7', 'cdefgh', '2-7'],
    ['bytes=5-', 'fghij', '5-9'],
    ['bytes=-2', 'ij', '8-9'],
    ['bytes=9-99', 'j', '9-9'],
    ['bytes=0-', 'abcdefghij', '0-9'],
  ]) {
    const response = await send({ Range: range });
    assert.equal(response.status, 206);
    assert.equal(response.headers.get('Content-Range'), 'bytes ' + contentRange + '/10');
    assert.equal(response.headers.get('Content-Length'), String(expected.length));
    assert.equal(await response.text(), expected);
  }
  const invalid = await send({ Range: 'bytes=10-' });
  assert.equal(invalid.status, 416);
  assert.equal(invalid.headers.get('Content-Range'), 'bytes */10');
  assert.equal((await send({}, 'HEAD')).headers.get('Accept-Ranges'), 'bytes');
  assert.equal(await (await send({ Range: 'bytes=0-1', 'If-Range': '"old"' })).text(), 'abcdefghij');
  assert.equal(await (await send({})).text(), 'abcdefghij');
}

async function main() {
  const server = createMatchmakerServer();
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  try {
    await contract((path, init) => fetch('http://127.0.0.1:' + server.address().port + path, init));
    console.log('PASS Node relay contract');
  } finally {
    server.close();
    server.closeAllConnections();
  }

  // Load the ES module in this CommonJS package without changing deployment exports.
  const source = fs.readFileSync(require.resolve('./worker.js'), 'utf8') + '\nexport { registrationsByIp };';
  const worker = await import('data:text/javascript;base64,' + Buffer.from(source).toString('base64'));
  const env = { ROOMS: mockKV() };
  await contract((path, init) => worker.default.fetch(new Request('https://relay.test' + path, init), env),
    worker.registrationsByIp);
  console.log('PASS Worker relay contract');
  for (const file of ['gameplay.mp4', 'hero.mp4']) {
    await videoContract(worker.default, file);
    console.log('PASS Worker video ranges for ' + file);
  }
}

main().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
