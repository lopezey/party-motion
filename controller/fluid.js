// Slow fluid background for the phone controller, matching the shared screen.
// Before joining it uses the lobby's teal palette; once joined it follows the
// player's color (--accent). It renders at low resolution and ~30 fps, because
// the fluid is soft anyway and phones need their battery for the motion sensors.
(() => {
  const canvas = document.querySelector("#fluid");
  const gl = canvas?.getContext("webgl", { antialias: false, alpha: false, powerPreference: "low-power" });
  if (!gl) return;

  const vertex = "attribute vec2 p; void main() { gl_Position = vec4(p, 0.0, 1.0); }";
  const fragment = `
precision mediump float;
uniform vec2 res; uniform float time; uniform vec3 c1, c2, c3, c4;
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
  float v = 0.0, a = 0.5; mat2 turn = mat2(0.8, 0.6, -0.6, 0.8);
  for (int i = 0; i < 5; i++) { v += a * noise(p); p = turn * p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
  return v;
}
void main() {
  vec2 uv = gl_FragCoord.xy / res.y * 1.4;
  float s = time * 0.05;
  vec2 q = vec2(fbm(uv + vec2(0.0, s)), fbm(uv + vec2(5.2, 1.3) - s));
  vec2 w = vec2(fbm(uv + 2.2 * q + vec2(1.7, 9.2) + s * 1.4), fbm(uv + 2.2 * q + vec2(8.3, 2.8) - s * 1.1));
  float f = fbm(uv + 2.6 * w);
  vec3 col = mix(c1, c2, smoothstep(0.15, 0.85, f));
  col = mix(col, c3, smoothstep(0.35, 0.95, length(q) * 0.85) * 0.85);
  col = mix(col, c4, smoothstep(0.62, 0.98, w.y) * 0.75);
  col += pow(smoothstep(0.55, 0.95, f), 3.0) * 0.18;
  gl_FragColor = vec4(col, 1.0);
}`;

  const compile = (type, source) => {
    const shader = gl.createShader(type);
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    return shader;
  };
  const program = gl.createProgram();
  gl.attachShader(program, compile(gl.VERTEX_SHADER, vertex));
  gl.attachShader(program, compile(gl.FRAGMENT_SHADER, fragment));
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return;
  gl.useProgram(program);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  const position = gl.getAttribLocation(program, "p");
  gl.enableVertexAttribArray(position);
  gl.vertexAttribPointer(position, 2, gl.FLOAT, false, 0, 0);
  const uniform = (name) => gl.getUniformLocation(program, name);
  const uRes = uniform("res");
  const uTime = uniform("time");
  const slots = ["c1", "c2", "c3", "c4"].map(uniform);

  const parse = (value) => {
    const hex = value.trim().replace("#", "");
    if (!/^[0-9a-f]{6}$/i.test(hex)) return null;
    return [0, 2, 4].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);
  };
  const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t);
  const LOBBY = [[0.07, 0.48, 0.54], [0.14, 0.71, 0.65], [0.54, 0.42, 0.94], [1, 0.36, 0.54]];
  const VIOLET = [0.54, 0.42, 0.94];
  const GOLD = [1, 0.85, 0.3];
  let palette = LOBBY;
  let paletteKey = "";

  // A player's palette: their color, a deeper shade, violet swirls and a warm highlight.
  function refreshPalette() {
    const joined = !document.querySelector("#controllerView")?.classList.contains("hidden");
    const accent = getComputedStyle(document.documentElement).getPropertyValue("--accent");
    const key = joined ? accent : "lobby";
    if (key === paletteKey) return;
    paletteKey = key;
    const color = joined ? parse(accent) : null;
    palette = color ? [mix(color, [0.05, 0.03, 0.12], 0.45), color, VIOLET, mix(color, GOLD, 0.5)] : LOBBY;
    palette.forEach((rgb, i) => gl.uniform3fv(slots[i], rgb));
  }

  const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const seed = Math.random() * 8;
  let last = 0;
  let frame = 0;
  function draw(now) {
    if (!still) requestAnimationFrame(draw);
    if (document.hidden || now - last < 33) return;
    last = now;
    if (frame++ % 30 === 0) refreshPalette();
    const scale = 0.4;
    const width = Math.max(1, Math.round(canvas.clientWidth * scale));
    const height = Math.max(1, Math.round(canvas.clientHeight * scale));
    if (canvas.width !== width || canvas.height !== height) {
      canvas.width = width;
      canvas.height = height;
    }
    gl.viewport(0, 0, width, height);
    gl.uniform2f(uRes, width, height);
    gl.uniform1f(uTime, seed + now / 1000);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }
  refreshPalette();
  requestAnimationFrame(draw);
})();
