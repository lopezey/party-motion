const elements = {
  joinView: document.querySelector("#joinView"), controllerView: document.querySelector("#controllerView"),
  room: document.querySelector("#room"), name: document.querySelector("#name"), joinButton: document.querySelector("#joinButton"),
  joinError: document.querySelector("#joinError"), statusText: document.querySelector("#statusText"),
  roomBadge: document.querySelector("#roomBadge"), playerName: document.querySelector("#playerName"),
  crowns: document.querySelector("#crowns"), points: document.querySelector("#points"), roundLabel: document.querySelector("#roundLabel"),
  gameTitle: document.querySelector("#gameTitle"), gameInstruction: document.querySelector("#gameInstruction"),
  motionPanel: document.querySelector("#motionPanel"), motionHint: document.querySelector("#motionHint"),
  bubble: document.querySelector("#bubble"), tiltMeter: document.querySelector("#tiltMeter"),
  shakeMeter: document.querySelector("#shakeMeter"), rotateMeter: document.querySelector("#rotateMeter"),
  calibrateButton: document.querySelector("#calibrateButton"), leaderControls: document.querySelector("#leaderControls"),
  leaderButton: document.querySelector("#leaderButton")
};

const params = new URLSearchParams(location.search);
elements.room.value = (params.get("room") || "").toUpperCase();
elements.name.value = localStorage.getItem("party-motion-name") || "";

let socket;
let wakeLock;
let sequence = 0;
let motionEnabled = false;
let joinedRoom = "";
let joinedName = "";
let reconnectTimer;
let isLeader = false;
let leaderCommand = "";
let latest = { x: 0, y: 0, z: 0, rx: 0, ry: 0, rz: 0, shake: 0 };
let gravityEstimate = { x: 0, y: 0, z: 0 };
let baseline = { x: 0, y: 0 };
let filtered = { x: 0, y: 0 };
let tiltOutput = { x: 0, y: 0 };
let filteredRotation = { x: 0, y: 0, z: 0 };
let baselineReady = false;
let calibration = null;
let lastSentAt = 0;
let lastMotionAt = 0;

const TILT_RANGE = 4.8;
const TILT_DEADZONE = 0.055;
const TILT_FILTER_RESPONSE = 11;
const TILT_OUTPUT_RESPONSE = 16;
const ROTATION_FILTER_RESPONSE = 14;
const SHAKE_DECAY = 7.5;

const clamp = (value, min = -1, max = 1) => Math.max(min, Math.min(max, value));
const magnitude3 = (x, y, z) => Math.sqrt(x * x + y * y + z * z);
const resumeKey = (room) => `party-motion-resume:${room}`;
const finite = (value) => Number.isFinite(value) ? value : 0;
const responseBlend = (response, dt) => 1 - Math.exp(-response * dt);

function shapedTilt(x, y) {
  const length = Math.hypot(x, y);
  if (length <= TILT_DEADZONE) return { x: 0, y: 0 };
  const strength = Math.pow(clamp((length - TILT_DEADZONE) / (1 - TILT_DEADZONE), 0, 1), 1.12);
  const scale = strength / Math.max(length, .0001);
  return { x: x * scale, y: y * scale };
}

function normalizedAxes(x, y) {
  const angle = screen.orientation?.angle ?? window.orientation ?? 0;
  if (angle === 90) return { x: -y, y: x };
  if (angle === -90 || angle === 270) return { x: y, y: -x };
  if (Math.abs(angle) === 180) return { x: -x, y: -y };
  return { x, y };
}

function setBubble(x, y) {
  const maxX = elements.motionPanel.clientWidth * .29;
  const maxY = elements.motionPanel.clientHeight * .25;
  elements.bubble.style.transform = `translate(${x * maxX}px, ${y * maxY}px)`;
}

function setMeters(tilt, shake, rotate) {
  elements.tiltMeter.style.width = `${Math.round(clamp(tilt, 0, 1) * 100)}%`;
  elements.shakeMeter.style.width = `${Math.round(clamp(shake, 0, 1) * 100)}%`;
  elements.rotateMeter.style.width = `${Math.round(clamp(rotate, 0, 1) * 100)}%`;
}

function sendMotion(now) {
  if (!socket || socket.readyState !== WebSocket.OPEN || now - lastSentAt < 33) return;
  lastSentAt = now;
  const x = calibration ? 0 : clamp(tiltOutput.x);
  const y = calibration ? 0 : clamp(tiltOutput.y);
  const rotationSpeed = magnitude3(filteredRotation.x, filteredRotation.y, filteredRotation.z);
  const rotate = clamp((rotationSpeed - 12) / 180, 0, 1);
  setBubble(x, y);
  setMeters(Math.hypot(x, y), latest.shake, rotate);
  socket.send(JSON.stringify({
    type: "motion", seq: ++sequence, time: Date.now(), tilt: [x, y],
    acceleration: [latest.x, latest.y, latest.z], shake: latest.shake,
    rotation: [filteredRotation.x, filteredRotation.y, filteredRotation.z]
  }));
}

function onDeviceMotion(event) {
  const gravity = event.accelerationIncludingGravity;
  if (!gravity || gravity.x == null || gravity.y == null) return;
  const now = performance.now();
  const dt = lastMotionAt ? clamp((now - lastMotionAt) / 1000, .004, .1) : 1 / 60;
  lastMotionAt = now;
  const gx = finite(gravity.x), gy = finite(gravity.y), gz = finite(gravity.z);
  const axes = normalizedAxes(gx, gy);

  if (!baselineReady) {
    filtered = { ...axes };
    baseline = { ...axes };
    gravityEstimate = { x: gx, y: gy, z: gz };
    baselineReady = true;
  } else {
    const tiltBlend = responseBlend(TILT_FILTER_RESPONSE, dt);
    filtered.x += (axes.x - filtered.x) * tiltBlend;
    filtered.y += (axes.y - filtered.y) * tiltBlend;
  }

  if (calibration) {
    calibration.x += filtered.x;
    calibration.y += filtered.y;
    calibration.samples += 1;
    if (now >= calibration.endsAt && calibration.samples >= 4) {
      baseline.x = calibration.x / calibration.samples;
      baseline.y = calibration.y / calibration.samples;
      calibration = null;
      tiltOutput = { x: 0, y: 0 };
      elements.calibrateButton.disabled = false;
      elements.motionHint.textContent = "Calibrated — neutral is locked in";
      setTimeout(() => elements.motionHint.textContent = "Motion connected", 1200);
    }
  }

  const desiredTilt = shapedTilt((filtered.x - baseline.x) / TILT_RANGE, (filtered.y - baseline.y) / TILT_RANGE);
  const outputBlend = responseBlend(TILT_OUTPUT_RESPONSE, dt);
  tiltOutput.x += (desiredTilt.x - tiltOutput.x) * outputBlend;
  tiltOutput.y += (desiredTilt.y - tiltOutput.y) * outputBlend;

  const linear = event.acceleration;
  const gravityBlend = responseBlend(4.5, dt);
  gravityEstimate.x += (gx - gravityEstimate.x) * gravityBlend;
  gravityEstimate.y += (gy - gravityEstimate.y) * gravityBlend;
  gravityEstimate.z += (gz - gravityEstimate.z) * gravityBlend;
  const ax = finite(linear?.x ?? gx - gravityEstimate.x);
  const ay = finite(linear?.y ?? gy - gravityEstimate.y);
  const az = finite(linear?.z ?? gz - gravityEstimate.z);
  const impulse = clamp((magnitude3(ax, ay, az) - 1.0) / 8.5, 0, 1);
  const shake = Math.max(impulse, latest.shake * Math.exp(-SHAKE_DECAY * dt));

  const rotation = event.rotationRate;
  const rotationBlend = responseBlend(ROTATION_FILTER_RESPONSE, dt);
  const rx = clamp(finite(rotation?.alpha), -720, 720);
  const ry = clamp(finite(rotation?.beta), -720, 720);
  const rz = clamp(finite(rotation?.gamma), -720, 720);
  filteredRotation.x += (rx - filteredRotation.x) * rotationBlend;
  filteredRotation.y += (ry - filteredRotation.y) * rotationBlend;
  filteredRotation.z += (rz - filteredRotation.z) * rotationBlend;

  latest = {
    x: ax, y: ay, z: az,
    rx: filteredRotation.x, ry: filteredRotation.y, rz: filteredRotation.z,
    shake
  };
  sendMotion(now);
}

function beginCalibration() {
  if (!baselineReady) {
    elements.motionHint.textContent = "Waiting for the motion sensor…";
    return;
  }
  calibration = { x: 0, y: 0, samples: 0, endsAt: performance.now() + 450 };
  tiltOutput = { x: 0, y: 0 };
  elements.calibrateButton.disabled = true;
  elements.motionHint.textContent = "Hold still for half a second…";
  setBubble(0, 0);
}

function rebaseForOrientation() {
  if (!baselineReady) return;
  baseline = { ...filtered };
  tiltOutput = { x: 0, y: 0 };
  elements.motionHint.textContent = "Screen rotated — neutral reset";
  setTimeout(() => elements.motionHint.textContent = "Motion connected", 1200);
}

async function enableMotion() {
  if (motionEnabled) return;
  if (typeof DeviceMotionEvent === "undefined") throw new Error("This browser does not provide motion sensors.");
  if (typeof DeviceMotionEvent.requestPermission === "function") {
    const permission = await DeviceMotionEvent.requestPermission();
    if (permission !== "granted") throw new Error("Motion permission was not granted.");
  }
  window.addEventListener("devicemotion", onDeviceMotion, { passive: true });
  motionEnabled = true;
}

async function requestWakeLock() {
  try { if ("wakeLock" in navigator) wakeLock = await navigator.wakeLock.request("screen"); }
  catch { /* Optional enhancement. */ }
}

function applyControllerState(message) {
  elements.roundLabel.textContent = message.roundLabel || "PARTY MOTION";
  elements.gameTitle.textContent = message.title || "Get ready";
  elements.gameInstruction.textContent = message.instructions || "Watch the shared screen.";
  if (Number.isFinite(message.crowns)) elements.crowns.textContent = message.crowns;
  if (Number.isFinite(message.points)) elements.points.textContent = message.points;
  elements.motionPanel.dataset.mode = message.game || "lobby";
  leaderCommand = message.hostCommand || "";
  elements.leaderButton.textContent = message.hostButtonLabel || "Waiting for host";
  elements.leaderButton.disabled = !message.hostButtonEnabled || !leaderCommand;
  elements.leaderControls.classList.toggle("hidden", !isLeader || !leaderCommand);
}

function applyLeaderStatus(value) {
  isLeader = Boolean(value);
  elements.leaderControls.classList.toggle("hidden", !isLeader || !leaderCommand);
}

function connect(room, name) {
  clearTimeout(reconnectTimer);
  joinedRoom = room;
  joinedName = name;
  const protocol = location.protocol === "https:" ? "wss:" : "ws:";
  const resume = localStorage.getItem(resumeKey(room)) || "";
  const url = `${protocol}//${location.host}/ws?role=controller&room=${encodeURIComponent(room)}&name=${encodeURIComponent(name)}&resume=${encodeURIComponent(resume)}`;
  socket = new WebSocket(url);
  socket.addEventListener("open", () => {
    elements.statusText.textContent = "Connected";
    document.querySelector(".status-dot").style.background = "#8cf28a";
  });
  socket.addEventListener("message", (event) => {
    const message = JSON.parse(event.data);
    if (message.type === "welcome") {
      elements.playerName.textContent = message.player.name;
      elements.roomBadge.textContent = message.roomCode;
      document.documentElement.style.setProperty("--accent", message.player.color);
      if (message.resumeToken) localStorage.setItem(resumeKey(room), message.resumeToken);
      applyLeaderStatus(message.isLeader);
    } else if (message.type === "controller_state") {
      applyControllerState(message);
    } else if (message.type === "leader_status") {
      applyLeaderStatus(message.isLeader);
    }
  });
  socket.addEventListener("close", () => {
    elements.statusText.textContent = "Reconnecting…";
    document.querySelector(".status-dot").style.background = "#ffd15c";
    reconnectTimer = setTimeout(() => connect(joinedRoom, joinedName), 1200);
  });
  socket.addEventListener("error", () => { elements.statusText.textContent = "Connection interrupted"; });
}

elements.joinButton.addEventListener("click", async () => {
  const room = elements.room.value.trim().toUpperCase();
  const name = elements.name.value.trim() || "Player";
  elements.joinError.textContent = "";
  if (!/^[A-Z0-9]{6}$/.test(room)) {
    elements.joinError.textContent = "Enter the six-character room code.";
    return;
  }
  elements.joinButton.disabled = true;
  try {
    const response = await fetch(`/api/rooms/${room}`);
    if (!response.ok) throw new Error("That room does not exist.");
    await enableMotion();
    await requestWakeLock();
    localStorage.setItem("party-motion-name", name);
    connect(room, name);
    elements.joinView.classList.add("hidden");
    elements.controllerView.classList.remove("hidden");
  } catch (error) {
    elements.joinError.textContent = error.message || "Could not join the room.";
    elements.joinButton.disabled = false;
  }
});

elements.calibrateButton.addEventListener("click", () => {
  beginCalibration();
});

screen.orientation?.addEventListener?.("change", rebaseForOrientation);
window.addEventListener("orientationchange", rebaseForOrientation);

elements.leaderButton.addEventListener("click", () => {
  if (!isLeader || !leaderCommand || socket?.readyState !== WebSocket.OPEN) return;
  elements.leaderButton.disabled = true;
  socket.send(JSON.stringify({ type: "party_command", command: leaderCommand }));
});

document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible") {
    lastMotionAt = 0;
    if (wakeLock?.released !== false) requestWakeLock();
  }
});
