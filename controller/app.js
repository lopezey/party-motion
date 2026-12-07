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
  leaderButton: document.querySelector("#leaderButton"), readyButton: document.querySelector("#readyButton"),
  roleBadge: document.querySelector("#roleBadge"), roleHint: document.querySelector("#roleHint"),
  setupCard: document.querySelector("#setupCard"), setupTitle: document.querySelector("#setupTitle"),
  calibrationProgress: document.querySelector("#calibrationProgress"),
  calibrationStatus: document.querySelector("#calibrationStatus")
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
let calibrated = false;
let orientationPending = false;
let sensorPaused = false;
let hostButtonEnabled = false;
let controllerMode = "lobby";
let lastPoints = null;
let lastCue = "";
let alertTimer;
// Which sign of gravity z means "screen up" on this phone (iOS and Android differ).
let faceSign = 0;
let faceDown = false;
let lastCrowns = null;
let lastTitle = "";
// Host-confirmed (or optimistically tapped) ready state for the minigame intro.
let readyState = false;
// Set when "Calibrate and ready" was tapped: ready is sent once calibration ends.
let pendingReady = false;
// False for spectators; older hosts omit it, so the button defaults to shown.
let canReady = true;

// The seven newer games send their catalog id as the mode, plus "<id>_tutorial".
const NEW_GAMES = ["freeze", "peekaboo", "hot", "slalom", "crank", "beat", "toss"];
const PLAY_MODES = ["tilt", "shake", "balance", ...NEW_GAMES];
const TUTORIAL_MODES = ["tutorial", "shake_tutorial", "balance_tutorial", ...NEW_GAMES.map((id) => `${id}_tutorial`)];
// One vibration per game event, so players feel what happened without looking down.
const CUE_BUZZ = {
  dance: 40, freeze: 450, slip: [60, 40, 60, 40, 200],
  stir: [80, 60, 80], caught: [300, 80, 300],
  hot: [90, 70, 90, 70, 90], pass: 30, pop: 600,
  gate: 25, miss: 15, crash: 220,
  perfect: 35, good: 20,
  bell: 80, throw: 40, land: 30, bullseye: [60, 40, 60, 40, 140]
};
// Events that also flash the whole phone screen.
const CUE_FLASH = ["freeze", "slip", "stir", "caught", "pop", "crash", "bullseye"];
// Peekaboo: gravity along the screen axis (m/s²) that counts as flipped, with hysteresis.
const FACE_FLIP = 3;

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

// Haptics are a bonus: unsupported browsers (iOS Safari) simply ignore them.
function buzz(pattern) {
  try { navigator.vibrate?.(pattern); } catch { /* Optional enhancement. */ }
}

// Restart a one-shot CSS animation on an element.
function pulse(element, className) {
  if (!element?.classList) return;
  element.classList.remove(className);
  void element.offsetWidth;
  element.classList.add(className);
}

function gameFamily(mode, label = "", family = "") {
  if (family && mode !== "results") return family;
  // The shared countdown/results modes borrow the color of the round they belong to.
  if (mode === "countdown" && label.includes("SHAKE")) return "shake";
  if (mode === "countdown" && label.includes("BALANCE")) return "balance";
  if (mode.startsWith("shake")) return "shake";
  if (mode.startsWith("balance")) return "balance";
  if (mode === "results") return "results";
  if (["tilt", "tutorial", "countdown"].includes(mode)) return "munch";
  return "lobby";
}

// Feedback for moments the player should feel without looking at the phone.
function celebrate(message, mode, previousMode) {
  if (mode === "countdown" && message.title !== lastTitle) {
    buzz(35);
    pulse(elements.gameTitle, "beat");
  }
  if (PLAY_MODES.includes(mode) && previousMode === "countdown") {
    buzz([90, 50, 90]);
    pulse(elements.gameTitle, "beat");
  }
  if (Number.isFinite(message.points) && lastPoints !== null && message.points > lastPoints) {
    pulse(elements.points.parentElement, "bump");
    if (mode === "tilt") buzz(30);
  }
  if (mode === "balance" && message.title === "BALANCED!" && lastTitle !== "BALANCED!") buzz(20);
  if (Number.isFinite(message.crowns) && lastCrowns !== null && message.crowns > lastCrowns) {
    pulse(elements.crowns.parentElement, "bump");
  }
  if (mode === "results" && previousMode !== "results") buzz([60, 60, 60, 60, 180]);
}

function setBubble(x, y) {
  if (["shake", "shake_tutorial", "hot", "hot_tutorial", "beat", "beat_tutorial", "freeze", "freeze_tutorial"].includes(controllerMode)) {
    elements.bubble.style.transform = `scale(${1 + latest.shake * .35})`;
    return;
  }
  const maxX = elements.motionPanel.clientWidth * .29;
  const maxY = elements.motionPanel.clientHeight * .25;
  if (["balance", "balance_tutorial", "slalom", "slalom_tutorial"].includes(controllerMode)) y = 0;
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
  const x = calibration || !calibrated ? 0 : clamp(tiltOutput.x);
  const y = calibration || !calibrated ? 0 : clamp(tiltOutput.y);
  const rotationSpeed = magnitude3(filteredRotation.x, filteredRotation.y, filteredRotation.z);
  const rotate = clamp((rotationSpeed - 12) / 180, 0, 1);
  setBubble(x, y);
  elements.motionPanel.style.setProperty("--energy", latest.shake.toFixed(2));
  setMeters(["balance", "balance_tutorial"].includes(controllerMode) ? Math.abs(x) : Math.hypot(x, y), latest.shake, rotate);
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
  if (sensorPaused) {
    sensorPaused = false;
    elements.motionHint.textContent = calibrated ? "Tilt gently to move. Return to neutral to stop." : "Sensor connected — calibrate to get ready";
  }
  const gx = finite(gravity.x), gy = finite(gravity.y), gz = finite(gravity.z);
  const axes = normalizedAxes(gx, gy);
  if (orientationPending) {
    filtered = { ...axes };
    baseline = { ...axes };
    orientationPending = false;
  }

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
    // Restart the hold window when the phone moves; averaging a moving phone
    // would otherwise report success with an unusable neutral position.
    if (Math.hypot(axes.x - calibration.anchor.x, axes.y - calibration.anchor.y) > .35) {
      calibration.anchor = { ...axes };
      calibration.x = 0;
      calibration.y = 0;
      calibration.samples = 0;
      calibration.startedAt = now;
      elements.calibrationStatus.textContent = "Phone moved — hold still to finish";
    }
    calibration.x += axes.x;
    calibration.y += axes.y;
    calibration.samples += 1;
    elements.calibrationProgress.value = Math.min(100, (now - calibration.startedAt) / 7);
    if (now - calibration.startedAt >= 700 && calibration.samples >= 8) {
      baseline.x = calibration.x / calibration.samples;
      baseline.y = calibration.y / calibration.samples;
      filtered = { ...baseline };
      calibration = null;
      calibrated = true;
      tiltOutput = { x: 0, y: 0 };
      // Players calibrate screen-up, so the current gravity sign means "face up".
      faceSign = Math.sign(gravityEstimate.z) || 1;
      faceDown = false;
      elements.calibrateButton.disabled = false;
      elements.calibrateButton.textContent = "Recalibrate";
      elements.setupCard.dataset.state = "ready";
      elements.setupTitle.textContent = "Ready to move";
      elements.calibrationStatus.textContent = "Calibrated — this is your neutral position";
      if (pendingReady) {
        pendingReady = false;
        sendReady(true);
      }
      elements.motionHint.textContent = "Tilt gently to move. Return to neutral to stop.";
      updateLeaderControls();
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
  checkFace();
  sendMotion(now);
}

// Peekaboo: report screen-up / screen-down flips to the TV as actions.
function checkFace() {
  if (!calibrated || !faceSign || !controllerMode.startsWith("peekaboo")) return;
  const up = gravityEstimate.z * faceSign;
  if (!faceDown && up < -FACE_FLIP) setFace(true);
  else if (faceDown && up > FACE_FLIP) setFace(false);
}

function setFace(down) {
  faceDown = down;
  sendFace();
  buzz(20);
}

function sendFace() {
  if (socket?.readyState !== WebSocket.OPEN) return;
  socket.send(JSON.stringify({ type: "action", action: faceDown ? "face_down" : "face_up" }));
}

// Feel (and see) one-shot game events: freeze, caught, pass, pop, perfect…
function handleCue(cue) {
  if (!cue || cue === lastCue) return;
  lastCue = cue;
  const name = cue.split(":")[0];
  if (CUE_BUZZ[name]) buzz(CUE_BUZZ[name]);
  pulse(elements.gameTitle, "beat");
  if (CUE_FLASH.includes(name)) {
    clearTimeout(alertTimer);
    elements.controllerView.dataset.alert = name;
    alertTimer = setTimeout(() => { delete elements.controllerView.dataset.alert; }, 900);
  }
}

function beginCalibration() {
  if (!baselineReady) {
    elements.motionHint.textContent = "Waiting for the motion sensor…";
    return;
  }
  calibration = { x: 0, y: 0, samples: 0, startedAt: performance.now(), anchor: { ...filtered } };
  calibrated = false;
  tiltOutput = { x: 0, y: 0 };
  elements.setupCard.dataset.state = "calibrating";
  elements.setupTitle.textContent = "Hold your phone still";
  elements.calibrationProgress.value = 0;
  elements.calibrationStatus.textContent = "Finding your neutral position…";
  elements.calibrateButton.disabled = true;
  elements.motionHint.textContent = "Keep this comfortable angle until the bar fills";
  releaseReady();
  updateLeaderControls();
  setBubble(0, 0);
}

function rebaseForOrientation() {
  if (!baselineReady) return;
  orientationPending = true;
  calibration = null;
  calibrated = false;
  elements.calibrateButton.disabled = false;
  elements.setupCard.dataset.state = "needed";
  elements.setupTitle.textContent = "Set your neutral position";
  elements.calibrationProgress.value = 0;
  elements.calibrationStatus.textContent = "Screen rotated — please calibrate again";
  tiltOutput = { x: 0, y: 0 };
  releaseReady();
  updateLeaderControls();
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
  const previousMode = controllerMode;
  elements.motionPanel.dataset.mode = message.game || "lobby";
  controllerMode = message.game || "lobby";
  elements.controllerView.dataset.mode = controllerMode;
  elements.controllerView.dataset.game = gameFamily(controllerMode, message.roundLabel || "", message.family || "");
  // Hot Slime: the holder's whole phone turns red until they pass it.
  elements.controllerView.dataset.hot = String(controllerMode === "hot" && (message.title || "").startsWith("YOU HAVE IT"));
  celebrate(message, controllerMode, previousMode);
  handleCue(message.cue);
  if (controllerMode.startsWith("peekaboo") && !previousMode.startsWith("peekaboo")) sendFace();
  lastTitle = message.title || "";
  if (Number.isFinite(message.points)) lastPoints = message.points;
  if (Number.isFinite(message.crowns)) lastCrowns = message.crowns;
  if (calibrated && !calibration && ["balance", "balance_tutorial"].includes(controllerMode)) {
    elements.motionHint.textContent = "Left / right only — follow the zone on the shared screen";
  } else if (calibrated && !calibration && controllerMode.startsWith("peekaboo")) {
    elements.motionHint.textContent = faceDown ? "Hidden — flip back up to collect" : "Screen up collects — flip face down to hide";
  }
  if (typeof message.ready === "boolean") readyState = message.ready;
  canReady = message.canReady !== false;
  if (!TUTORIAL_MODES.includes(controllerMode)) {
    readyState = false;
    pendingReady = false;
  }
  updateReadyButton();
  leaderCommand = message.hostCommand || "";
  elements.leaderButton.textContent = message.hostButtonLabel || "Waiting for host";
  hostButtonEnabled = Boolean(message.hostButtonEnabled);
  updateLeaderControls();
}

function updateReadyButton() {
  const button = elements.readyButton;
  button.classList.toggle("hidden", !canReady || !TUTORIAL_MODES.includes(controllerMode));
  button.dataset.ready = String(readyState && calibrated);
  if (calibration) button.textContent = "Hold still…";
  else if (!calibrated) button.textContent = "Calibrate and ready";
  else button.textContent = readyState ? "✓ You're ready" : "Ready";
}

function sendReady(value) {
  if (socket?.readyState !== WebSocket.OPEN) return;
  readyState = value;
  socket.send(JSON.stringify({ type: "action", action: value ? "ready" : "unready" }));
  if (value) buzz(25);
  updateReadyButton();
}

// Calibration was lost or restarted: a ready player must not count as ready
// with a dead neutral position. Ready is re-sent once calibration finishes.
function releaseReady() {
  if (readyState && TUTORIAL_MODES.includes(controllerMode)) {
    sendReady(false);
    pendingReady = true;
  }
  updateReadyButton();
}

function onReadyTap() {
  if (!canReady || !TUTORIAL_MODES.includes(controllerMode) || calibration) return;
  if (!calibrated) {
    pendingReady = true;
    beginCalibration();
    updateReadyButton();
    return;
  }
  sendReady(!readyState);
}

function applyLeaderStatus(value) {
  isLeader = Boolean(value);
  elements.roleBadge.textContent = isLeader ? "PARTY LEADER" : "PLAYER";
  updateLeaderControls();
}

function updateLeaderControls() {
  const needsCalibration = ["start_party", "start_round"].includes(leaderCommand) && !calibrated;
  elements.leaderButton.disabled = !hostButtonEnabled || !leaderCommand || needsCalibration || socket?.readyState !== WebSocket.OPEN;
  elements.leaderControls.classList.toggle("hidden", !isLeader || !leaderCommand);
  elements.roleHint.textContent = isLeader
    ? needsCalibration ? "Calibrate your phone, then start when everyone is ready." : "You control the party. Check everyone is ready before starting."
    : "The party leader starts the round. Calibrate while you wait.";
  elements.setupCard.classList.toggle("hidden", calibrated && (PLAY_MODES.includes(controllerMode) || controllerMode === "countdown"));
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
    elements.controllerView.dataset.connection = "open";
    elements.statusText.textContent = "Connected";
    document.querySelector(".status-dot").style.background = "#8cf28a";
    updateLeaderControls();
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
    elements.controllerView.dataset.connection = "lost";
    elements.statusText.textContent = "Reconnecting…";
    document.querySelector(".status-dot").style.background = "#ffd15c";
    elements.roleHint.textContent = "Reconnecting automatically. Keep this page open.";
    elements.leaderButton.disabled = true;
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
  elements.joinButton.textContent = "Connecting…";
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
    elements.joinButton.textContent = "Try joining again";
  }
});

// Room codes are always six letters/numbers: clean up typing and paste as it happens.
elements.room.addEventListener("input", () => {
  const cleaned = elements.room.value.toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 6);
  if (cleaned !== elements.room.value) elements.room.value = cleaned;
  elements.room.dataset.complete = String(cleaned.length === 6);
  if (cleaned.length === 6 && !elements.name.value) elements.name.focus();
});
elements.room.addEventListener("keydown", (event) => {
  if (event.key === "Enter") elements.name.focus();
});
elements.name.addEventListener("keydown", (event) => {
  if (event.key === "Enter") elements.joinButton.click();
});
elements.room.dataset.complete = String(elements.room.value.length === 6);

elements.readyButton.addEventListener("click", onReadyTap);

elements.calibrateButton.addEventListener("click", () => {
  beginCalibration();
});

screen.orientation?.addEventListener?.("change", rebaseForOrientation);
window.addEventListener("orientationchange", rebaseForOrientation);

elements.leaderButton.addEventListener("click", () => {
  if (!isLeader || !leaderCommand || elements.leaderButton.disabled || socket?.readyState !== WebSocket.OPEN) return;
  elements.leaderButton.disabled = true;
  socket.send(JSON.stringify({ type: "party_command", command: leaderCommand }));
});

// A permission grant does not guarantee readings (background tabs and some
// embedded browsers suspend sensors). Give a recoverable status, not success.
setInterval(() => {
  // Re-send the Peekaboo face state in case an action was lost on the way.
  if (controllerMode === "peekaboo" && calibrated) sendFace();
  if (!motionEnabled || document.visibilityState !== "visible") return;
  if (!lastMotionAt || performance.now() - lastMotionAt > 2000) {
    sensorPaused = true;
    calibration = null;
    elements.calibrateButton.disabled = false;
    elements.motionHint.textContent = "No motion readings — keep this page open in Safari or Chrome";
    elements.calibrationStatus.textContent = "Sensor paused — restore motion readings, then calibrate";
    calibrated = false;
    elements.calibrationProgress.value = 0;
    elements.setupCard.dataset.state = "needed";
    releaseReady();
    updateLeaderControls();
  }
}, 1000);

document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible") {
    lastMotionAt = 0;
    if (wakeLock?.released !== false) requestWakeLock();
  }
});
