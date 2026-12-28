/* The poster stage: one WebGL2 canvas behind the whole page, no libraries.

   Every poster is one instance of a quad. For each "formation" (the wall, the pile, the screenshot, the
   library, …) it has a place, stored in a data texture. The vertex shader blends any two formations, so
   scrolling only changes a few numbers and nothing is uploaded per frame. */
(() => {
  const FOV = 36 * Math.PI / 180, CAM = 10, ROWS = 4;
  const VIEW_H = 2 * CAM * Math.tan(FOV / 2);           // world units that fit the window's height at z = 0
  const LAYERS = 160, TW = 220, TH = 330, SHEETS = 4;

  const BG = `
    uniform vec2 uRes; uniform vec3 uMood1, uMood2; uniform float uTime, uFade;
    float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
    vec3 backdrop(vec2 frag) {
      vec2 p = (frag - .5 * uRes) / uRes.y;
      vec2 a = vec2(-.55 + .10 * sin(uTime * .11), .30 + .08 * cos(uTime * .13));
      vec2 b = vec2(.60 + .10 * cos(uTime * .09), -.38 + .08 * sin(uTime * .12));
      vec3 c = vec3(.024, .024, .034);
      c += uMood1 * exp(-dot(p - a, p - a) * 2.3) + uMood2 * exp(-dot(p - b, p - b) * 2.0);
      return c + (hash(frag) - .5) * .012;              // a little noise, so the gradient never bands
    }`;

  const VERT = `#version 300 es
    precision highp float; precision highp int; precision highp sampler2D;
    in vec2 aQuad; in float aLayer, aRank;
    uniform sampler2D uForm; uniform int uA, uB; uniform float uT, uFall, uArc, uTime, uAspect, uIntro, uVel, uFocal;
    uniform vec3 uCam; uniform float uPitch; uniform vec2 uPivot, uTilt; uniform vec2 uPointer; uniform float uPointerOn, uLean, uScan, uRanked;
    out vec2 vUv; out float vLayer, vDim, vBlur, vSheen, vScan; out vec4 vTint; flat out float vId;
    vec4 row(int f, int r) { return texelFetch(uForm, ivec2(gl_InstanceID, f * ${ROWS} + r), 0); }
    float h1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
    vec3 rx(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(v.x, v.y * c - v.z * s, v.y * s + v.z * c); }
    vec3 ry(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(v.x * c + v.z * s, v.y, -v.x * s + v.z * c); }
    vec3 rz(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(v.x * c - v.y * s, v.x * s + v.y * c, v.z); }
    // Where a poster stands in a formation at this moment, after the formation's own slow turn.
    void place(int f, float pivot, float tilt, out vec3 pos, out vec3 rot, out float size) {
      vec4 a = row(f, 0), b = row(f, 1), d = row(f, 3);
      float turn = uTime * b.w;
      vec3 p = ry(a.xyz, turn);
      pos = rx(p, tilt) + vec3(0., 0., pivot);
      rot = vec3(b.x + turn * d.z, b.y, b.z);
      size = a.w;
    }
    void main() {
      float id = float(gl_InstanceID), r1 = h1(id + 1.), r2 = h1(id + 7.3), r3 = h1(id + 3.7);
      vec4 da = row(uA, 3), db = row(uB, 3);
      float t = clamp(uT * 1.6 - db.w * .6, 0., 1.);
      float smoothT = t * t * t * (t * (t * 6. - 15.) + 10.);
      float fallT = t < .78 ? pow(t / .78, 2.2) : 1. - .05 * sin((t - .78) / .22 * 3.14159);
      vec3 pa, pb, ra, rb; float sa, sb;
      place(uA, uPivot.x, uTilt.x, pa, ra, sa); place(uB, uPivot.y, uTilt.y, pb, rb, sb);
      // Falling: cards of the wall that are beside or behind the camera come from above instead of through the lens.
      float over = uFall * smoothstep(5., 7., pa.z);
      pa = mix(pa, vec3(pa.x * .5, 7.5 + r1 * 4., r2 * 5. - 3.), over);
      // The ones already on the ground come into view together, without a bounce or a scatter.
      float ground = uFall * step(pa.y, -6.4), arc = uArc * (1. - ground);
      float e = mix(smoothT, fallT, uFall * (1. - ground));
      vec3 pos = mix(pa, pb, e), rot = mix(ra, rb, e); float size = mix(sa, sb, e);
      float mid = sin(3.14159 * e), ang = r1 * 6.2832;
      pos += arc * mid * vec3(cos(ang), sin(ang) * .7, .4 + r2);
      rot += arc * mid * vec3(r2 - .5, r3 - .5, r1 - .5) * 1.6;
      // Opening: dealt out from the middle of the screen.
      float it = clamp(uIntro * 1.7 - r2 * .7, 0., 1.); it = 1. - pow(1. - it, 4.);
      if (ground < .5 && pa.y < 6.8) { pos = mix(vec3(0., -.4, -2.), pos, it); size *= it; rot.z += (1. - it) * (r1 - .5) * 5.; }
      rot.y += uVel * (r3 - .5) * .5;                    // scrolling fast ruffles the cards
      // Camera
      vec3 c = pos - uCam; c = rx(c, uPitch);
      float depth = max(-c.z, .05);
      size *= smoothstep(1.2, 4.2, depth);               // cards shrink away before they hit the lens; never see-through
      vec2 ndc = vec2(c.x / uAspect, c.y) * uFocal / depth;
      // The cards around the pointer brighten, and where a formation lets them (uLean) swell gently toward you, together.
      vec2 away = (ndc - uPointer) * vec2(uAspect, 1.);
      float near = exp(-dot(away, away) * 7.) * uPointerOn, lean = near * uLean;
      vec3 q = vec3(aQuad.x, aQuad.y * 1.5, 0.) * size;
      rot.x += away.x * lean * .5; rot.y -= away.y * lean * .5;
      vec4 ta = row(uA, 2), tb = row(uB, 2);
      vec3 n = ry(rx(vec3(0., 0., 1.), rot.y), rot.x);
      vec3 v = ry(rx(rz(q * (1. + lean * .015), rot.z), rot.y), rot.x);
      vec3 w = rx(pos + v - uCam, uPitch); w.z += lean * .28;
      float zn = .1, zf = 80.;
      gl_Position = vec4(w.x * uFocal / uAspect, w.y * uFocal, (zf + zn) / (zn - zf) * w.z + 2. * zf * zn / (zn - zf), -w.z);
      // Paper never cuts through paper: a whole card is in front of another or behind it. Who is in front is a fixed
      // order while they hang, fall and lie in the pile (aRank), and the distance of the card's middle everywhere else.
      float mid1 = max(-c.z, zn), flatZ = ((zf + zn) / (zn - zf) * -mid1 + 2. * zf * zn / (zn - zf)) / mid1;
      gl_Position.z = mix(flatZ, .9 - 1.8 * aRank, uRanked) * -w.z;
      vUv = vec2(aQuad.x + .5, .5 - aQuad.y); vLayer = aLayer; vTint = mix(ta, tb, e);
      vDim = mix(da.x, db.x, e) + near * .2 * step(.01, size);
      vBlur = mix(da.y, db.y, e);
      vSheen = pow(max(dot(normalize(n), normalize(vec3(.35, .55, .75))), 0.), 18.) * .22;
      vScan = pos.y + v.y; vId = id;
    }`;

  const FRAG = `#version 300 es
    precision highp float; precision highp sampler2DArray;
    in vec2 vUv; in float vLayer, vDim, vBlur, vSheen, vScan; in vec4 vTint; flat in float vId; out vec4 o;
    uniform sampler2DArray uArt; uniform vec4 uLoaded; uniform vec3 uAvg[${LAYERS}]; uniform float uScan, uScanOn; uniform vec2 uHush, uHushAt; uniform vec4 uClip; uniform float uClipOn;
    ${BG}
    void main() {
      vec2 q = abs(vUv - .5) * vec2(1., 1.5) - (vec2(.5, .75) - .06);
      float d = length(max(q, 0.)) - .06, aa = fwidth(d), alpha = (1. - smoothstep(-aa, aa * .3, d));
      // The posters that land in the app's grid are cut off where its window ends.
      if (vId < 20.5) { vec2 f = gl_FragCoord.xy; alpha *= 1. - uClipOn * (1. - step(uClip.x, f.x) * step(uClip.y, f.y) * step(f.x, uClip.z) * step(f.y, uClip.w)); }
      if (alpha < .02) discard;
      int layer = int(vLayer + .5);
      float ready = uLoaded[layer / ${LAYERS / SHEETS}];
      vec2 uv = gl_FrontFacing ? vUv : vec2(1. - vUv.x, vUv.y);   // both sides are printed; the back is in shade
      vec3 art = mix(uAvg[layer] * .8, texture(uArt, vec3(uv, vLayer), vBlur - .35).rgb, ready);
      if (!gl_FrontFacing) art *= .5;
      float edge = smoothstep(-.022, -.004, d);
      art += edge * .10 + vSheen;
      art = mix(art, vTint.rgb * (.72 + .5 * dot(art, vec3(.3, .6, .1))), vTint.a);
      float read = smoothstep(-.05, .05, vScan - uScan);   // already passed by the scanning light
      art *= mix(1., mix(.32, 1.08, read), uScanOn);
      art += uScanOn * vec3(1., .42, .36) * exp(-pow((vScan - uScan) * 9., 2.)) * .9;
      // Posters step back where the headline sits.
      vec2 p = ((gl_FragCoord.xy / uRes) - uHushAt) * vec2(uRes.x / uRes.y, 1.);
      float hush = 1. - uHush.x * exp(-dot(p * vec2(.62, 1.25), p * vec2(.62, 1.25)) * uHush.y);
      float v = clamp(vDim * hush, 0., 1.) * uFade;
      o = vec4(mix(backdrop(gl_FragCoord.xy), art, v), alpha);
    }`;
  const VBG = `#version 300 es
    in vec2 aQuad; void main() { gl_Position = vec4(aQuad * 2., .9999, 1.); }`;
  const FBG = `#version 300 es
    precision highp float; out vec4 o; ${BG}
    void main() { o = vec4(backdrop(gl_FragCoord.xy), 1.); }`;

  const rng = seed => () => { seed |= 0; seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };

  class Stage {
    constructor(canvas) {
      this.canvas = canvas;
      const gl = this.gl = canvas.getContext("webgl2", { antialias: true, alpha: false, powerPreference: "high-performance" });
      if (!gl) throw new Error("no WebGL2");
      this.small = Math.min(innerWidth, innerHeight) < 600;
      this.N = this.small ? 640 : 1100;
      this.mesh = this.program(VERT, FRAG); this.back = this.program(VBG, FBG);
      const quad = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, quad);
      gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-.5, -.5, .5, -.5, -.5, .5, .5, .5]), gl.STATIC_DRAW);
      const layers = new Float32Array(this.N), r = rng(5);
      for (let i = 0; i < this.N; i++) layers[i] = i < LAYERS ? i : Math.floor(r() * LAYERS);
      this.layers = layers;
      this.vao = gl.createVertexArray(); gl.bindVertexArray(this.vao);
      const q = gl.getAttribLocation(this.mesh.p, "aQuad"), l = gl.getAttribLocation(this.mesh.p, "aLayer");
      gl.enableVertexAttribArray(q); gl.vertexAttribPointer(q, 2, gl.FLOAT, false, 0, 0);
      gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, layers, gl.STATIC_DRAW);
      gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, 1, gl.FLOAT, false, 0, 0); gl.vertexAttribDivisor(l, 1);
      const k = gl.getAttribLocation(this.mesh.p, "aRank"); this.rankBuf = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, this.rankBuf); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(this.N), gl.STATIC_DRAW);
      gl.enableVertexAttribArray(k); gl.vertexAttribPointer(k, 1, gl.FLOAT, false, 0, 0); gl.vertexAttribDivisor(k, 1);
      this.vaoBack = gl.createVertexArray(); gl.bindVertexArray(this.vaoBack); gl.bindBuffer(gl.ARRAY_BUFFER, quad);
      const qb = gl.getAttribLocation(this.back.p, "aQuad"); gl.enableVertexAttribArray(qb); gl.vertexAttribPointer(qb, 2, gl.FLOAT, false, 0, 0);
      this.art = gl.createTexture(); gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D_ARRAY, this.art);
      gl.texStorage3D(gl.TEXTURE_2D_ARRAY, 6, gl.RGBA8, TW, TH, LAYERS);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
      for (const w of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D_ARRAY, w, gl.CLAMP_TO_EDGE);
      const an = gl.getExtension("EXT_texture_filter_anisotropic");
      if (an) gl.texParameterf(gl.TEXTURE_2D_ARRAY, an.TEXTURE_MAX_ANISOTROPY_EXT, 4);
      this.formTex = gl.createTexture();
      this.loadedAt = [0, 0, 0, 0]; this.avg = new Float32Array(LAYERS * 3).fill(.12);
      gl.enable(gl.DEPTH_TEST); gl.enable(gl.SAMPLE_ALPHA_TO_COVERAGE);
      this.formations = []; this.names = {};
    }

    program(vs, fs) {
      const gl = this.gl, p = gl.createProgram();
      for (const [type, src] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) {
        const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s);
        if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
        gl.attachShader(p, s);
      }
      gl.linkProgram(p);
      if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
      const u = {}, n = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS);
      for (let i = 0; i < n; i++) { const name = gl.getActiveUniform(p, i).name.replace("[0]", ""); u[name] = gl.getUniformLocation(p, name); }
      return { p, u };
    }

    async load(base) {
      const { avg } = await (await fetch(base + "cast.json")).json();
      avg.forEach((h, i) => { for (let k = 0; k < 3; k++) this.avg[i * 3 + k] = parseInt(h.slice(k * 2, k * 2 + 2), 16) / 255; });
      const gl = this.gl, per = LAYERS / SHEETS;
      await Promise.all(Array.from({ length: SHEETS }, async (_, s) => {
        const img = new Image(); img.src = `${base}${s}.webp`; await img.decode();
        const c = document.createElement("canvas"); c.width = TW; c.height = TH;
        const x = c.getContext("2d", { willReadFrequently: true });
        for (let i = 0; i < per; i++) {
          x.drawImage(img, (i % 8) * TW, Math.floor(i / 8) * TH, TW, TH, 0, 0, TW, TH);
          gl.activeTexture(gl.TEXTURE1);
          gl.texSubImage3D(gl.TEXTURE_2D_ARRAY, 0, 0, 0, s * per + i, TW, TH, 1, gl.RGBA, gl.UNSIGNED_BYTE, c);
          if (i % 10 === 9) await new Promise(requestAnimationFrame);   // never block scrolling
        }
        gl.activeTexture(gl.TEXTURE1); gl.generateMipmap(gl.TEXTURE_2D_ARRAY);
        this.loadedAt[s] = performance.now();
      }));
    }

    /* A formation: place(i, random) returns {x,y,z, s, yaw,pitch,roll, spin,follow, tint,mix, dim,blur, delay}. */
    form(name, opts, place) {
      const f = this.names[name] ?? (this.names[name] = this.formations.length), r = rng(f * 977 + 11);
      const d = new Float32Array(this.N * ROWS * 4);
      for (let i = 0; i < this.N; i++) {
        const p = place(i, r) || {}, delay = p.delay ?? r();
        const at = (row, a, b, c, e) => d.set([a || 0, b || 0, c || 0, e || 0], (row * this.N + i) * 4);
        at(0, p.x, p.y, p.z, p.s); at(1, p.yaw, p.pitch, p.roll, p.spin);
        at(2, ...(p.tint || [0, 0, 0]), p.mix); at(3, p.dim ?? 1, p.blur, p.follow, delay);
      }
      this.formations[f] = { pivot: 0, tilt: 0, cam: [0, 0, CAM], pitch: 0, pointer: 1, lean: 1, sway: 1, hush: 0, hushAt: [.5, .5], mood: [[.05, .06, .12], [.12, .04, .035]], ...opts, d };
    }

    /* The fixed order of the cards, 0 at the back to 1 in front, for formations with `ranked`. */
    order(ranks) { const gl = this.gl; gl.bindBuffer(gl.ARRAY_BUFFER, this.rankBuf); gl.bufferData(gl.ARRAY_BUFFER, ranks, gl.STATIC_DRAW); }

    commit() {
      const gl = this.gl, all = new Float32Array(this.formations.length * this.N * ROWS * 4);
      this.formations.forEach((f, i) => all.set(f.d, i * this.N * ROWS * 4));
      gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, this.formTex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, this.N, this.formations.length * ROWS, 0, gl.RGBA, gl.FLOAT, all);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    }

    resize(w, h) {
      this.w = w; this.h = h; this.unit = VIEW_H / h;    // world units per CSS pixel at z = 0
      const dpr = Math.min(devicePixelRatio || 1, this.small ? 2 : 1.75, Math.sqrt(5.2e6 / (w * h)));
      this.dpr = dpr * (this.quality || 1); this.canvas.width = Math.round(w * this.dpr); this.canvas.height = Math.round(h * this.dpr);
    }

    /* s: {a, b, t, fall, arc, time, intro, vel, pointer:[x,y], pointerOn, scan, scanOn, fade, clip, clipOn, mood, moodAmount} */
    draw(s) {
      const gl = this.gl, A = this.formations[this.names[s.a]], B = this.formations[this.names[s.b]];
      const e = s.t * s.t * (3 - 2 * s.t), mix = (a, b) => a + (b - a) * e, mixv = (a, b) => a.map((v, i) => mix(v, b[i]));
      const W = this.canvas.width, H = this.canvas.height, now = performance.now();
      const sway = mix(A.sway, B.sway), cam = mixv(A.cam, B.cam);
      cam[0] += s.pointer[0] * .55 * sway; cam[1] += s.pointer[1] * .3 * sway;
      const mood = [0, 1].map(k => mixv(A.mood[k], B.mood[k]).map((v, i) => s.mood ? v + (s.mood[k][i] - v) * s.moodAmount : v));
      gl.viewport(0, 0, W, H); gl.clear(gl.DEPTH_BUFFER_BIT);
      for (const { p, u } of [this.back, this.mesh]) {
        gl.useProgram(p);
        gl.uniform2f(u.uRes, W, H); gl.uniform3fv(u.uMood1, mood[0]); gl.uniform3fv(u.uMood2, mood[1]); gl.uniform1f(u.uTime, s.time);
      }
      const u = this.mesh.u;
      gl.uniform1i(u.uForm, 0); gl.uniform1i(u.uArt, 1); gl.uniform1i(u.uA, this.names[s.a]); gl.uniform1i(u.uB, this.names[s.b]);
      for (const [k, v] of Object.entries({ uT: s.t, uFall: s.fall, uArc: s.arc, uAspect: W / H, uIntro: s.intro, uVel: s.vel, uFocal: 1 / Math.tan(FOV / 2), uPitch: mix(A.pitch, B.pitch), uPointerOn: s.pointerOn * mix(A.pointer, B.pointer), uLean: mix(A.lean, B.lean), uRanked: mix(A.ranked ? 1 : 0, B.ranked ? 1 : 0), uScan: s.scan, uScanOn: s.scanOn, uFade: s.fade, uClipOn: s.clipOn }))
        if (u[k]) gl.uniform1f(u[k], v || 0);
      gl.uniform3fv(u.uCam, cam); gl.uniform2f(u.uPivot, A.pivot, B.pivot); gl.uniform2f(u.uTilt, A.tilt, B.tilt); gl.uniform2fv(u.uPointer, s.pointer);
      gl.uniform2f(u.uHush, mix(A.hush, B.hush), this.small ? 5 : 4.2); gl.uniform2fv(u.uHushAt, mixv(A.hushAt, B.hushAt));
      gl.uniform4fv(u.uClip, s.clip);
      gl.uniform4fv(u.uLoaded, this.loadedAt.map(t => t ? Math.min(1, (now - t) / 700) : 0)); gl.uniform3fv(u.uAvg, this.avg);
      gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, this.formTex);
      gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D_ARRAY, this.art);
      gl.useProgram(this.mesh.p); gl.bindVertexArray(this.vao); gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, this.N);
      gl.useProgram(this.back.p); gl.bindVertexArray(this.vaoBack); gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    }
  }
  window.PosterStage = Stage; window.PosterStage.VIEW_H = VIEW_H; window.PosterStage.rng = rng;
})();
