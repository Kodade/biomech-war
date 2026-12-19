// Run the shipped Node directory and two Godot peers on ephemeral local ports.
const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const { createSocket } = require('node:dgram');
const { once } = require('node:events');
const { mkdirSync, mkdtempSync, rmSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join } = require('node:path');
const { createMatchmakerServer } = require('../relay-server/server');

async function run() {
  const temp = mkdtempSync(join(tmpdir(), 'biomech-lobby-'));
  const server = createMatchmakerServer();
  const children = [];
  try {
    server.listen(0, '127.0.0.1');
    await once(server, 'listening');
    const url = 'http://127.0.0.1:' + server.address().port;
    const socket = createSocket('udp4');
    socket.bind(0, '127.0.0.1');
    await once(socket, 'listening');
    const port = String(socket.address().port);
    socket.close();
    await once(socket, 'close');

    async function play(role, script, args, expected, onPort) {
      const home = join(temp, script + '-' + role);
      mkdirSync(home);
      const child = spawn(process.env.GODOT || 'godot', [
        '--headless', '--path', '.', '-s', 'res://tests/' + script + '.gd', '--', role, ...args,
      ], {
        cwd: join(__dirname, '..'),
        timeout: 40000,
        env: { ...process.env, HOME: home, CFFIXED_USER_HOME: home, XDG_DATA_HOME: home },
      });
      children.push(child);
      let log = '';
      for (const stream of [child.stdout, child.stderr]) {
        stream.on('data', data => {
          log += data;
          const match = onPort && log.match(/^PORT (\d+)$/m);
          if (match) {
            onPort(match[1]);
            onPort = null;
          }
        });
      }
      const [status, signal] = await once(child, 'close');
      console.log(role, log);
      assert.equal(status, 0, role + ' exited with ' + (signal || status));
      assert.doesNotMatch(log, /ERROR:|SCRIPT ERROR|Parse Error|Failed to load script/);
      assert.match(log, expected);
    }

    if (process.argv.includes('--rotation')) {
      await Promise.all(['host', 'guest'].map(role =>
        play(role, 'test_rotation_vote', [temp, url, port], /PASS rotation vote/)));
      return;
    }

    await Promise.all(['host', 'guest'].map(role =>
      play(role, 'playtest_lobby', [temp, url, port], /PASS two rounds on one connection/)));

    // Also exercise the readiness timeout, slow loader and dedicated recycle.
    for (const role of ['host', 'dedicated']) {
      let listening;
      const ready = new Promise(resolve => { listening = resolve; });
      const script = 'test_round_lifecycle';
      const done = /RESULT: PASS/;
      const serverRun = play(role, script, ['0'], done, listening);
      const actualPort = await Promise.race([ready, serverRun]);
      assert.ok(actualPort, 'server exited before listening');
      await Promise.all([serverRun, play('client', script, [actualPort], done)]);
      rmSync(join(temp, script + '-client'), { recursive: true, force: true });
    }
  } finally {
    for (const child of children) {
      if (child.exitCode === null && child.signalCode === null) child.kill();
    }
    server.close();
    rmSync(temp, { recursive: true, force: true });
  }
}

run().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
