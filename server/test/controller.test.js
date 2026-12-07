const { test } = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');

function controller() {
  const nodes = new Map();
  function node(id) {
    if (!nodes.has(id)) {
      const classes = new Set();
      nodes.set(id, {
        value: '', textContent: '', disabled: false, dataset: {}, clientWidth: 360, clientHeight: 240, classes,
        style: { setProperty() {} }, addEventListener() {},
        classList: {
          toggle(name, on) { if (on ?? !classes.has(name)) classes.add(name); else classes.delete(name); },
          add(name) { classes.add(name); }, remove(name) { classes.delete(name); }
        }
      });
    }
    return nodes.get(id);
  }
  let now = 100;
  let watchdog;
  const vibrations = [];
  const context = vm.createContext({
    document: { querySelector: node, documentElement: node('html'), visibilityState: 'visible', addEventListener() {} },
    screen: { orientation: { angle: 0, addEventListener() {} } }, window: { addEventListener() {} },
    location: { search: '', protocol: 'https:', host: 'example.test' },
    localStorage: { getItem() { return ''; }, setItem() {} }, URLSearchParams,
    performance: { now: () => now }, WebSocket: { OPEN: 1 }, navigator: { vibrate: (pattern) => vibrations.push(pattern) },
    setTimeout() {}, clearTimeout() {}, setInterval(fn) { watchdog = fn; }
  });
  const sent = [];
  context.sent = sent;
  const source = fs.readFileSync(path.resolve(__dirname, '../../controller/app.js'), 'utf8');
  vm.runInContext(source + `\n globalThis.probe = {
    sample: onDeviceMotion, calibrate: beginCalibration, rotate: rebaseForOrientation,
    state: applyControllerState, leader: applyLeaderStatus,
    enable() { motionEnabled = true; socket = { readyState: 1, send(m) { sent.push(m); } }; },
    tapReady: () => onReadyTap(), readyState: () => readyState,
    read() { return { calibrated, calibrating: Boolean(calibration), x: tiltOutput.x, baseline: { ...baseline } }; }
  };`, context);
  const api = context.probe;
  api.enable();
  function sample(x = 0, y = 0) {
    now += 20;
    api.sample({ accelerationIncludingGravity: { x, y, z: 9.81 }, acceleration: { x: 0, y: 0, z: 0 } });
  }
  return { api, node, sample, vibrations, sent: () => sent.map((m) => JSON.parse(m)), watchdog: () => { now += 3000; watchdog(); } };
}

test('calibration completes only after a stable hold and unlocks leader start', () => {
  const c = controller();
  c.api.state({ hostCommand: 'start_round', hostButtonEnabled: true });
  c.api.leader(true);
  assert.equal(c.node('#leaderButton').disabled, true);
  c.sample(); c.api.calibrate();
  for (let i = 0; i < 20; i++) c.sample();
  c.sample(2); // Movement restarts the hold, rather than averaging into success.
  for (let i = 0; i < 20; i++) c.sample(2);
  assert.equal(c.api.read().calibrated, false);
  for (let i = 0; i < 20; i++) c.sample(2);
  assert.equal(c.api.read().calibrated, true);
  assert.equal(c.node('#leaderButton').disabled, false);
  assert.equal(c.node('#calibrationProgress').value, 100);
  assert.equal(c.node('#roleBadge').textContent, 'PARTY LEADER');
});

test('rotation invalidates calibration and uses readings in the new screen axes', () => {
  const c = controller(); c.sample(2); c.api.calibrate();
  for (let i = 0; i < 40; i++) c.sample(2);
  c.api.rotate(); c.sample(-3);
  assert.equal(c.api.read().calibrated, false);
  assert.equal(c.api.read().baseline.x, -3);
  assert.equal(c.api.read().x, 0);
});

test('sensor interruption releases calibration and permits recovery', () => {
  const c = controller(); c.sample(); c.api.calibrate(); c.watchdog();
  assert.equal(c.api.read().calibrating, false);
  assert.equal(c.node('#calibrateButton').disabled, false);
  assert.match(c.node('#motionHint').textContent, /No motion readings/);
  c.sample(); c.api.calibrate();
  for (let i = 0; i < 40; i++) c.sample();
  assert.equal(c.api.read().calibrated, true);
});

test('balance feedback stays horizontal and ignores forward tilt in its meter', () => {
  const c = controller(); c.sample(); c.api.calibrate();
  for (let i = 0; i < 40; i++) c.sample();
  c.api.state({ game: 'balance', title: 'BALANCED!', instructions: 'Follow the zone.' });
  for (let i = 0; i < 40; i++) c.sample(0, 4);
  assert.equal(c.node('#bubble').style.transform, 'translate(0px, 0px)');
  assert.equal(c.node('#tiltMeter').style.width, '0%');
  assert.match(c.node('#motionHint').textContent, /Left \/ right only/);
  for (let i = 0; i < 40; i++) c.sample(2, 4);
  assert.match(c.node('#bubble').style.transform, /^translate\([0-9.]+px, 0px\)$/);
  assert.notEqual(c.node('#tiltMeter').style.width, '0%');
});

test('countdown, go and scoring give haptic feedback and tag the game family', () => {
  const c = controller();
  c.api.state({ game: 'countdown', title: 'Starting in 3', points: 0 });
  assert.equal(c.node('#controllerView').dataset.game, 'munch');
  assert.equal(c.vibrations.length, 1);
  c.api.state({ game: 'countdown', title: 'Starting in 3', points: 0 });
  assert.equal(c.vibrations.length, 1, 'repeated state must not buzz again');
  c.api.state({ game: 'tilt', title: 'Motion Munch', points: 0 });
  assert.equal(JSON.stringify(c.vibrations.at(-1)), '[90,50,90]');
  c.api.state({ game: 'tilt', title: 'Motion Munch', points: 1 });
  assert.equal(c.vibrations.at(-1), 30);
  c.api.state({ game: 'shake', title: 'Shake Sprint', points: 1 });
  assert.equal(c.node('#controllerView').dataset.game, 'shake');
});

test('ready button calibrates first, then sends ready', () => {
  const c = controller();
  c.sample();
  c.api.state({ game: 'tutorial' });
  assert.equal(c.node('#readyButton').classes.has('hidden'), false);
  assert.equal(c.node('#readyButton').textContent, 'Calibrate and ready');
  c.api.tapReady();
  assert.equal(c.node('#readyButton').textContent, 'Hold still…');
  for (let i = 0; i < 40; i++) c.sample();
  assert.deepEqual(c.sent().filter((m) => m.type === 'action'), [{ type: 'action', action: 'ready' }]);
  assert.equal(c.node('#readyButton').textContent, "✓ You're ready");
});

test('ready button follows host ready state and toggles', () => {
  const c = controller();
  c.sample(); c.api.calibrate();
  for (let i = 0; i < 40; i++) c.sample();
  c.api.state({ game: 'shake_tutorial', ready: true });
  assert.equal(c.node('#readyButton').textContent, "✓ You're ready");
  assert.equal(c.node('#readyButton').dataset.ready, 'true');
  c.api.tapReady();
  assert.deepEqual(c.sent().at(-1), { type: 'action', action: 'unready' });
  assert.equal(c.node('#readyButton').textContent, 'Ready');
  c.api.state({ game: 'shake', ready: false });
  assert.equal(c.node('#readyButton').classes.has('hidden'), true);
  assert.equal(c.api.readyState(), false);
});

test('spectators never see the Ready button', () => {
  const c = controller();
  c.api.state({ game: 'tutorial', canReady: false });
  assert.equal(c.node('#readyButton').classes.has('hidden'), true);
});

test('losing calibration while ready un-readies, then re-readies after calibrating', () => {
  const c = controller();
  c.sample(); c.api.calibrate();
  for (let i = 0; i < 40; i++) c.sample();
  c.api.state({ game: 'tutorial', ready: true });
  c.api.rotate();
  assert.deepEqual(c.sent().filter((m) => m.type === 'action').at(-1), { type: 'action', action: 'unready' });
  assert.equal(c.node('#readyButton').textContent, 'Calibrate and ready');
  c.sample(); c.api.calibrate();
  for (let i = 0; i < 40; i++) c.sample();
  assert.deepEqual(c.sent().filter((m) => m.type === 'action').at(-1), { type: 'action', action: 'ready' });
});
