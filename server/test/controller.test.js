const { test } = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');

function controller() {
  const nodes = new Map();
  function node(id) {
    if (!nodes.has(id)) nodes.set(id, {
      value: '', textContent: '', disabled: false, dataset: {}, clientWidth: 360, clientHeight: 240,
      style: { setProperty() {} }, classList: { toggle() {}, add() {}, remove() {} }, addEventListener() {}
    });
    return nodes.get(id);
  }
  let now = 100;
  let watchdog;
  const context = vm.createContext({
    document: { querySelector: node, documentElement: node('html'), visibilityState: 'visible', addEventListener() {} },
    screen: { orientation: { angle: 0, addEventListener() {} } }, window: { addEventListener() {} },
    location: { search: '', protocol: 'https:', host: 'example.test' },
    localStorage: { getItem() { return ''; }, setItem() {} }, URLSearchParams,
    performance: { now: () => now }, WebSocket: { OPEN: 1 }, navigator: {},
    setTimeout() {}, clearTimeout() {}, setInterval(fn) { watchdog = fn; }
  });
  const source = fs.readFileSync(path.resolve(__dirname, '../../controller/app.js'), 'utf8');
  vm.runInContext(source + `\n globalThis.probe = {
    sample: onDeviceMotion, calibrate: beginCalibration, rotate: rebaseForOrientation,
    state: applyControllerState, leader: applyLeaderStatus,
    enable() { motionEnabled = true; socket = { readyState: 1, send() {} }; },
    read() { return { calibrated, calibrating: Boolean(calibration), x: tiltOutput.x, baseline: { ...baseline } }; }
  };`, context);
  const api = context.probe;
  api.enable();
  function sample(x = 0, y = 0) {
    now += 20;
    api.sample({ accelerationIncludingGravity: { x, y, z: 9.81 }, acceleration: { x: 0, y: 0, z: 0 } });
  }
  return { api, node, sample, watchdog: () => { now += 3000; watchdog(); } };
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
