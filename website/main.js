/* The page's director. One number, `u`, says how many screens of the take have been scrolled; every
   scene, caption, screenshot move and poster formation is a function of it, so scrolling back plays it
   in reverse. stage.js draws the posters. */
(() => {
  const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const root = document.documentElement;

  // ---------- Film ----------
  const video = $("#filmVideo"), frame = $("#filmFrame");
  $("#playBtn").addEventListener("click", () => { video.controls = true; video.play(); });
  video.addEventListener("play", () => frame.classList.add("playing"));
  video.addEventListener("ended", () => frame.classList.remove("playing"));   // when only paused, the video's own controls are there

  // ---------- FAQ: open and close smoothly ----------
  const still = matchMedia("(prefers-reduced-motion: reduce)");
  $$(".faq details").forEach((d) => {
    const a = $(".a", d);
    $("summary", d).addEventListener("click", (e) => {
      if (still.matches) return;
      e.preventDefault();
      const ease = { duration: 320, easing: "cubic-bezier(.16,1,.3,1)" };
      if (d.open) a.animate([{ height: a.offsetHeight + "px", opacity: 1 }, { height: "0px", opacity: 0 }], ease).onfinish = () => { d.open = false; };
      else { d.open = true; a.animate([{ height: "0px", opacity: 0 }, { height: a.scrollHeight + "px", opacity: 1 }], ease); }
    });
  });
  const openHash = () => { const d = location.hash && document.getElementById(location.hash.slice(1)); if (d && d.tagName === "DETAILS") { d.open = true; d.scrollIntoView({ block: "center" }); } };
  addEventListener("hashchange", openHash); openHash();
  $$('a[href="#open-anyway"]').forEach((a) => a.addEventListener("click", () => setTimeout(openHash)));

  if (!root.classList.contains("live")) return;
  let stage;
  try { stage = new PosterStage($("#stage")); } catch (e) { root.classList.remove("live"); return; }
  $("#stage").addEventListener("webglcontextlost", () => location.reload());
  still.addEventListener("change", () => location.reload());

  // ---------- Small maths ----------
  const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), mix = (a, b, t) => a + (b - a) * t;
  const ramp = (v, a, b) => clamp((v - a) / (b - a)), smooth = (v, a, b) => { const t = ramp(v, a, b); return t * t * (3 - 2 * t); };
  const outExpo = (t) => t >= 1 ? 1 : 1 - Math.pow(2, -10 * t);
  // Keyframes: [[u, x, y, …], …], eased between neighbours.
  const keys = (k, u) => {
    if (u <= k[0][0]) return k[0].slice(1);
    for (let i = 1; i < k.length; i++) if (u < k[i][0]) { const t = smooth(u, k[i - 1][0], k[i][0]); return k[i].slice(1).map((v, j) => mix(k[i - 1][j + 1], v, t)); }
    return k[k.length - 1].slice(1);
  };

  // ---------- Elements ----------
  const take = $(".take"), set = $(".set"), win = $("#win"), scr = $$(".scr"), cursor = $("#cursor"), shot = $("#shot"), beam = $("#beam");
  const found = $$("#found li"), count = $("#count"), end = $("#end"), endSet = $(".end-set"), endIcon = $("#endIcon"), endCopy = $(".end-copy"), cards = $$(".card");
  const timed = $$("[data-at]").map((el) => ({ el, at: el.dataset.at.split(" ").map(Number), fx: el.dataset.fx || "rise", last: "" }));
  const PACE = parseFloat(getComputedStyle(root).getPropertyValue("--pace"));

  // The app's window is 1512 x 858 points; its poster grid sits here.
  const IW = 1512, IH = 858, COLS = [234, 416, 599, 781, 963, 1145, 1328], ROWS = [76, 405, 735], CW = 160, CH = 240;
  let W, H, phone, unit, L;

  // ---------- Layout ----------
  function layout() {
    W = root.clientWidth; H = set.offsetHeight; phone = W <= 820; const low = H < 520;   // low: a phone on its side
    stage.resize(W, H); unit = stage.unit;
    // The app window: whole on a computer, a close-up on a phone.
    const top = low ? 68 : 84, b = {};
    if (phone) { b.w = W - 32; b.h = Math.round(H * .5); b.base = b.w / 730; }
    else { b.h = Math.min(H - top - (low ? 110 : 176), (W * .86) * IH / IW); b.w = b.h * IW / IH; b.base = b.w / IW; }
    b.x = (W - b.w) / 2; b.y = top;
    // Laid out at the largest size it is ever shown, and scaled down from there, so it is never soft.
    b.big = phone ? 1 : Math.max(1, W * .7 / b.w);
    win.style.width = b.w * b.big + "px"; win.style.height = b.h * b.big + "px"; win.style.borderRadius = 14 * b.big + "px";
    scr.forEach((i) => { i.style.width = IW * b.base * b.big + "px"; });
    $(".under").style.top = b.y + b.h + (phone ? 24 : 28) + "px";
    $$(".beat").forEach((x) => { x.style.top = phone ? b.y + b.h + 24 + "px" : "50%"; });
    // The screenshot being read.
    const cols = phone && !low ? 3 : 6, rows = 12 / cols, head = low ? 112 : phone ? 150 : 176, bar = 46, label = low ? 10 : 34, pad = phone ? 14 : 26, room = Math.min(phone ? W - 32 : W * .84, 1120) - 2 * pad;
    let cw = Math.min((room - (cols - 1) * 20) / cols, ((H - head - (low ? 14 : phone ? 100 : 40) - bar - 8) / rows - label) / 1.5);
    let gap = Math.min((room - cols * cw) / (cols - 1), Math.max(20, 134 - cw)), side = pad;   // far enough apart for the names to fit
    // On a phone the names are wider than the posters: equal columns, so the outer names stay inside the frame.
    if (phone && !low) { const col = (W - 32 - 8) / cols; cw = Math.min(cw, col - 14); gap = Math.min(col, Math.max(cw + 20, 134)) - cw; side = gap / 2 + 4; }
    const s = { w: cols * cw + (cols - 1) * gap + 2 * side, h: bar + rows * (cw * 1.5 + label) + 8, y: head, cw };
    s.x = (W - s.w) / 2;
    s.cells = Array.from({ length: 12 }, (_, i) => ({ x: s.x + side + (i % cols) * (cw + gap) + cw / 2, y: s.y + bar + Math.floor(i / cols) * (cw * 1.5 + label) + cw * .75 }));
    if (phone && !low) [s.cells[9], s.cells[10]] = [s.cells[10], s.cells[9]];   // the longest name goes in the middle
    Object.assign(shot.style, { left: s.x + "px", top: s.y + "px", width: s.w + "px", height: s.h + "px" });
    $(".read h2").style.top = (low ? 62 : phone ? 92 : 88) + "px"; $("#found").hidden = low;
    found.forEach((li, i) => { li.style.width = cw + gap + "px"; li.dataset.x = s.cells[i].x - (cw + gap) / 2; li.dataset.y = s.cells[i].y + cw * .75 + 7; });
    // The icon at the end.
    const ic = { s: Math.min(H * (low ? .35 : .42), 380, W * .64) }; ic.y = low ? 74 + ic.s / 2 : H * .33;
    Object.assign(endIcon.style, { width: ic.s + "px" }); endIcon.style.transform = `translate(-50%, ${ic.y - ic.s / 2}px)`;
    endCopy.style.top = ic.y + ic.s / 2 + (phone ? 28 : 36) + "px";
    L = { b, s, ic, low };
    formations();
  }

  // Screen point to world, on the plane the camera shows at true size.
  const wx = (x) => (x - W / 2) * unit, wy = (y) => (H / 2 - y) * unit;

  // Camera inside the app window, for a picture point and a zoom, kept within the picture.
  function view([cx, cy, z]) {
    const k = L.b.base * z, n = L.b.big, hw = L.b.w / 2 / k, hh = L.b.h / 2 / k;
    cx = clamp(cx, hw, Math.max(hw, IW - hw)); cy = clamp(cy, hh, Math.max(hh, IH - hh));
    return { x: L.b.w / 2 - cx * k, y: L.b.h / 2 - cy * k, z, k, n };
  }

  // Cells of a poster mosaic in the shape of some text, centred on 0,0, in pixels.
  function lettering(text, maxW, maxH, want) {
    const c = document.createElement("canvas"), x = c.getContext("2d", { willReadFrequently: true });
    const font = (n) => `800 ${n}px ${getComputedStyle(root).getPropertyValue("--font")}`;
    x.font = font(200);
    let m = x.measureText(text), ink = m.actualBoundingBoxAscent + m.actualBoundingBoxDescent, size = 200 * Math.min(maxW / m.width, maxH / ink);
    c.width = Math.ceil(maxW); c.height = Math.ceil(maxH);
    x.font = font(size); m = x.measureText(text); x.textAlign = "center"; x.fillStyle = "#fff";
    x.fillText(text, c.width / 2, (c.height + m.actualBoundingBoxAscent - m.actualBoundingBoxDescent) / 2);
    const d = x.getImageData(0, 0, c.width, c.height).data, on = (px, py) => d[(Math.round(py) * c.width + Math.round(px)) * 4 + 3] > 120;
    for (let cw = 4; ; cw += .5) {
      const out = [], ch = cw * 1.5;
      for (let py = ch / 2; py < c.height - 1; py += ch) for (let px = cw / 2; px < c.width - 1; px += cw) if (on(px, py)) out.push([px - c.width / 2, c.height / 2 - py]);
      if (out.length <= want) return { cells: out, cw, h: (m.actualBoundingBoxAscent + m.actualBoundingBoxDescent) };
    }
  }

  // ---------- Where every poster stands ----------
  const MOOD = {
    warm: [[.05, .055, .10], [.17, .045, .035]], cold: [[.03, .045, .07], [.03, .035, .05]], coral: [[.05, .045, .09], [.20, .05, .04]],
    blue: [[.035, .09, .13], [.02, .05, .09]], earth: [[.14, .07, .04], [.08, .04, .03]], olive: [[.12, .10, .04], [.07, .055, .03]],
  };
  // The ones without a part: a far, soft crowd behind the scene.
  const crowd = (r, dim = .3, keep = 1) => { if (r() > keep) return { x: (r() - .5) * 22, y: (r() - .5) * 14, z: -9, s: 0 }; const a = r() * 6.283, y = (r() - .5) * 15; return { x: Math.sin(a) * 15, y, z: Math.cos(a) * 15, yaw: a + Math.PI, s: 1.5, spin: .012, follow: 1, dim, blur: 2.2 }; };

  function formations() {
    const N = stage.N, R = 7, per = 56, rows = 7, wall = per * rows, behind = wall + (stage.small ? 110 : 200), b = L.b;
    // The pile: everything you meant to watch. The nearer a card lies, the higher it is in the order; the far ones
    // of the wall go to the back, and the twelve that make the next scene lie on top.
    const pr = PosterStage.rng(977 + 11), ranks = new Float32Array(N), pileAt = [];
    const lie = (r) => {
      const a = r() * 6.283, d = Math.sqrt(-2 * Math.log(1 - r() * .985)) * (phone ? 1.5 : 2.3), x = Math.cos(a) * d * (phone ? .8 : 1.5), z = Math.sin(a) * d * .8 - .4;
      const hill = 2.1 * Math.exp(-(x * x / (phone ? 3 : 9) + z * z / 4)) * r();
      return { x, y: -2.75 + hill, z, pitch: -1.35 + (r() - .5) * .75, yaw: (r() - .5) * .7, roll: r() * 6.283, s: .82, dim: .5 + .35 * r(), delay: r() };
    };
    const lying = Array.from({ length: N - 12 }, () => lie(pr)).sort((p, q) => (p.y - q.y) * Math.sin(.2) + (p.z - q.z) * Math.cos(.2));
    const who = [], rest = []; for (let i = 0; i < N; i++) if (i < 21 || i > 32) (i >= wall && i < behind ? who : rest).push([pr(), i]);
    [...who, ...rest.sort((p, q) => p[0] - q[0])].forEach(([, i], k) => { pileAt[i] = lying[k]; ranks[i] = k / N; if (i >= behind) lying[k].delay = .25; });
    for (let k = 0; k < 12; k++) {
      const x = ((k * 5 % 12) / 11 - .5) * (phone ? 2.6 : 6.4), z = .2 + pr() * 1.5;
      pileAt[21 + k] = { x, y: -2.7 + 1.5 * Math.exp(-(x * x / (phone ? 3 : 9) + z * z / 4)), z, pitch: -1.15 + (pr() - .5) * .3, yaw: (pr() - .5) * .4, roll: (pr() - .5) * 2.4, s: .82, dim: .82, delay: .5 + pr() * .5 };
      ranks[21 + k] = (N - 12 + k) / N;
    }
    stage.order(ranks);
    // Hero: standing inside a wall of posters.
    stage.form("wall", { ranked: true, pivot: 7, hush: phone ? .86 : .9, mood: MOOD.warm }, (i, r) => {
      if (i >= behind) return { ...pileAt[i], y: pileAt[i].y - 7, z: pileAt[i].z - 7 };   // the ground: already lying below the screen
      if (i >= wall) { const a = (r() - .5) * 2.6; return { x: Math.sin(a) * 13, y: (r() - .5) * 12, z: -Math.cos(a) * 13, yaw: -a, s: 1.4, dim: .2, blur: 2 }; }
      // Walk the cast in a scattered order so neighbours differ.
      const j = (i * 149) % wall, col = j % per, row = Math.floor(j / per), a = col / per * 6.283, y = (row - (rows - 1) / 2 + (col % 2 ? .25 : -.25)) * 1.17;
      const rad = R - y * y * .075 + (col % 2 ? .09 : -.09) + (r() - .5) * .12;   // columns step in and out, so neighbours overlap without crossing
      return { x: Math.sin(a) * rad, y, z: -Math.cos(a) * rad, yaw: -a, pitch: y * .045, roll: 0, s: .72, spin: .018, follow: 1, dim: .92, blur: 0, delay: r() * .8 };
    });
    stage.form("pile", { ranked: true, cam: [0, 1.4, 10], pitch: .2, pointer: .5, lean: 0, sway: .5, mood: MOOD.cold }, (i) => pileAt[i]);
    // The screenshot: twelve of them, in rows.
    stage.form("shot", { ranked: true, sway: 0, pointer: 0, mood: MOOD.coral }, (i, r) => {
      const c = L.s.cells[i - 21];
      return c ? { x: wx(c.x), y: wy(c.y), z: 0, s: L.s.cw * unit, delay: .3 + r() * .5 } : crowd(r, .11, .3);
    });
    // A whirl on the way into order.
    stage.form("whirl", { tilt: .5, sway: .4, pointer: 0, mood: MOOD.coral }, (i, r) => {
      const a = r() * 6.283, d = 1.2 + Math.pow(r(), .7) * 5.4;
      return { x: Math.cos(a) * d, z: Math.sin(a) * d, y: (r() - .5) * (6.4 - d), yaw: -a + 1.57, roll: .15, s: .5, spin: .5, follow: 1, dim: .9 };
    });
    // The library: posters land exactly on the app's own grid.
    const v = view(CAMS[0][0].slice(1));
    stage.form("library", { sway: 0, pointer: 0, mood: MOOD.warm }, (i, r) => {
      if (i >= 21) return crowd(r, .13, .3);
      const px = COLS[i % 7] + CW / 2, py = ROWS[Math.floor(i / 7)] + CH / 2;
      return { x: wx(b.x + v.x + px * v.k), y: wy(b.y + v.y + py * v.k), z: 0, s: CW * v.k * unit, delay: (i % 7) / 9 + Math.floor(i / 7) * .1 };
    });
    // Picks: one you love, and what circles it.
    const big = phone ? 1.35 : 1.9, spread = phone ? .62 : 1;
    stage.form("orbit", { tilt: .17, pivot: -.8, cam: [0, -.55, 10], hush: .97, hushAt: [.5, .1], mood: MOOD.blue }, (i, r) => {
      if (i === 19) return { y: .5, z: .6, s: big, delay: .5 };
      const n = i > 19 ? i - 1 : i, rings = [[14, 2.9, .5, .16], [24, 4.5, .56, -.1], [36, 6.3, .62, .07]];
      let k = n;
      for (const [cnt, rad, s, spin] of rings) { if (k < cnt) { const a = k / cnt * 6.283; return { x: Math.cos(a) * rad * spread, z: Math.sin(a) * rad * spread, y: Math.sin(a * 3) * .12, s: s * (phone ? .8 : 1), spin, dim: .95 }; } k -= cnt; }
      return crowd(r, .14, .3);
    });
    // Year in Review: posters write the numbers.
    for (const [name, text, mood] of [["hours", "1,020", MOOD.coral], ["titles", "77", MOOD.earth], ["added", "358", MOOD.warm]]) {
      const t = lettering(text, W * (phone ? .92 : .8), H * .44, Math.floor(N * .92)), n = t.cells.length;
      stage.form(name, { sway: .5, pointer: 1, mood }, (i, r) => {
        const c = t.cells[(i * 397) % N];
        if (!c) return crowd(r, .12);
        return { x: c[0] * unit, y: (c[1] + H * .07) * unit, z: (r() - .5) * .12, s: t.cw * .93 * unit, roll: (r() - .5) * .05, tint: [1.3, .62, .52], mix: .52, blur: 0, delay: ramp(c[0], -W * .4, W * .4) * .8 + r() * .2 };
      });
      L[name] = t.h;
    }
    $$(".num").forEach((p, k) => { p.style.top = H * .43 + L[["hours", "titles", "added"][k]] / 2 + (phone ? 22 : 34) + "px"; });
    // Behind the reading part of the page: a few, far away.
    stage.form("calm", { sway: 1, pointer: 0, mood: MOOD.warm }, (i, r) => crowd(r, phone ? .13 : .3, .16));
    // The icon: three cards made of posters.
    const k = Math.floor(Math.sqrt((N - 40) / 3)), u = L.ic.s / 512 * unit, cx = 0, cy = wy(L.ic.y), cw = 170 / k * u;
    stage.form("icon", { sway: 0, pointer: 0, mood: MOOD.coral }, (i, r) => {
      const card = Math.floor(i / (k * k)), n = i % (k * k); if (card > 2) return crowd(r, .15);
      const lx = ((n % k) + .5) / k - .5, ly = .5 - (Math.floor(n / k) + .5) / k, roll = [.258, -.258, 0][card], mxy = [[186, 256], [326, 256], [256, 250]][card];
      const x = lx * 170, y = ly * 255, c = Math.cos(roll), s = Math.sin(roll);
      // The play triangle, in the icon's own numbers.
      const tx = 256 + x, ty = 250 - y, play = card === 2 && tx > 212 && Math.abs(ty - 250) < (306 - tx) * .54;
      return { x: cx + (mxy[0] - 256 + x * c - y * s) * u, y: cy + (256 - mxy[1] + x * s + y * c) * u, z: card === 2 ? .12 : card * .04, s: cw * .97, roll,
        tint: card === 0 ? [.92, .27, .33] : card === 1 ? [1, .56, .42] : play ? [.95, .28, .28] : [1.15, 1.15, 1.15], mix: .86, dim: 1.05, delay: r() };
    });
    stage.commit();
  }

  // ---------- The score ----------
  // [from, to, formation, next formation, falling?, how far they scatter on the way]
  const SCORE = [[.35, 1.7, "wall", "pile", 1, .5], [2.75, 3.6, "pile", "shot", 0, 1.1], [4.95, 5.55, "shot", "whirl", 0, .6], [5.55, 6.25, "whirl", "library", 0, .3],
    [11.45, 12.3, "library", "orbit", 0, .5], [13.45, 14.35, "orbit", "hours", 0, 1.4], [15.05, 15.65, "hours", "titles", 0, .9], [16.2, 16.75, "titles", "added", 0, .9], [17.5, 18.4, "added", "calm", 0, 1.6]];
  // Inside the window: per screen, [u, picture x, y, zoom].
  const WIDE = [
    [[7.35, 756, 429, 1], [7.95, 1160, 640, 1.75]],
    [[7.9, 756, 429, 1.12], [8.55, 540, 460, 1.42], [9.2, 540, 480, 1.48]],
    [[9.05, 620, 420, 1.3], [9.7, 640, 425, 1.34], [10.3, 720, 425, 1.36]],
    [[10.15, 756, 429, 1], [10.8, 620, 340, 1.22], [11.5, 660, 360, 1.24]]];
  // On a phone, a close-up whose left edge falls between columns, so no word starts cut off.
  const CLOSE = [
    [[7.35, 575, 300, 1], [7.95, 1233, 640, 1.3]],
    [[7.9, 590, 380, 1], [8.55, 551, 460, 1.12], [9.2, 542, 470, 1.15]],
    [[9.05, 563, 400, 1.08], [10.3, 548, 400, 1.13]],
    [[10.15, 365, 300, 1], [11.5, 357, 330, 1.06]]];
  let CAMS = WIDE;
  const POINTER = [[7.4, 1000, 300], [7.86, 1262, 790], [7.95, 1262, 790], [7.96, 900, 640], [8.55, 548, 545], [9.0, 560, 560]];
  const CLICKS = [7.88, 8.68];
  const TONES = [[7.9, null], [8, MOOD.blue], [9.1, MOOD.earth], [10.2, MOOD.olive]];

  // ---------- Pointer ----------
  const aim = [0, 0], ptr = [0, 0]; let ptrOn = 0, ptrWant = 0;
  if (matchMedia("(hover: hover)").matches) {
    addEventListener("pointermove", (e) => { aim[0] = e.clientX / W * 2 - 1; aim[1] = 1 - e.clientY / H * 2; ptrWant = 1; }, { passive: true });
    document.addEventListener("pointerleave", () => { ptrWant = 0; });
  }

  // ---------- One frame ----------
  const css = (el, prop, v) => { if (el["_" + prop] !== v) { el["_" + prop] = v; el.style[prop] = v; } };

  function captions(u) {
    for (const t of timed) {
      const [a, b, c, d] = t.at, i = a < 0 ? 1 : outExpo(ramp(u, a, b)), o = ramp(u, c, d), op = Math.min(ramp(u, a, a + (b - a) * .7) || (a < 0 ? 1 : 0), 1 - ramp(o, 0, .8));
      let tr;
      if (t.fx === "fade") tr = "none";
      else if (t.fx === "roll") tr = `translateY(${phone ? 0 : -50}%) translateY(${((1 - i) * 90 - o * o * (phone ? 16 : 90)).toFixed(1)}px) rotateX(${((1 - i) * -38 + o * o * 30).toFixed(1)}deg)`;
      else tr = `translateY(${((1 - i) * 56 - o * o * (phone ? 16 : 64)).toFixed(1)}px)`;
      const k = op.toFixed(3) + tr;
      if (k === t.last) continue;
      t.last = k; t.el.style.opacity = op.toFixed(3); t.el.style.transform = tr; t.el.classList.toggle("off", op < .3);
    }
  }

  function reading(u) {
    const p = ramp(u, 3.65, 4.6), y = p * L.s.h; let n = 0;
    css(beam, "transform", `translateY(${y.toFixed(1)}px)`); css(beam, "opacity", (smooth(u, 3.6, 3.7) * (1 - smooth(p, .94, 1))).toFixed(3));
    const gone = 1 - smooth(u, 4.9, 5.1);
    found.forEach((li) => {
      const t = u > 3.6 ? clamp((L.s.y + y - li.dataset.y + 26) / 40) : 0; if (t > .5) n++;
      css(li, "opacity", (t * gone).toFixed(3)); css(li, "transform", `translate(${(+li.dataset.x).toFixed(1)}px, ${(+li.dataset.y + (1 - t) * 10).toFixed(1)}px)`);
    });
    const label = n === 1 ? "1 title found" : n + " titles found";
    if (count.textContent !== label) count.textContent = label;
    return { scan: wy(L.s.y + y), on: smooth(u, 3.45, 3.65) * (1 - smooth(u, 4.95, 5.2)) };
  }

  function tour(u) {
    const b = L.b, shown = smooth(u, 6.2, 6.38), away = smooth(u, 11.35, 11.9);
    css(win, "opacity", (shown * (1 - smooth(u, 11.6, 11.9))).toFixed(3));
    if (u < 6 || u > 12) return;
    CAMS = phone ? CLOSE : WIDE;
    // Beside the captions on a computer: larger, and running off the right edge.
    const side = phone ? 0 : smooth(u, 7.75, 8.35), scale = mix(1, Math.max(.8, W * .7 / b.w), side), w = b.w * scale, h = b.h * scale;
    const x = mix(b.x, W * .365, side), y = mix(b.y, (H - h) / 2 + 20, side) - away * H * .5;
    const lean = side * (1 - .55 * smooth(u, 8, 11.2)) * -9;
    css(win, "transform", `perspective(1800px) translate(${x.toFixed(2)}px, ${y.toFixed(2)}px) scale(${(scale / b.big).toFixed(5)}) rotateY(${lean.toFixed(2)}deg) rotateX(${(away * 32).toFixed(2)}deg)`);
    css(win, "transformOrigin", "0 0");
    const on = [1, smooth(u, 7.92, 8.02), smooth(u, 9.05, 9.25), smooth(u, 10.15, 10.35)]; let v0;
    scr.forEach((img, i) => {
      const hidden = on[i] === 0 || (on[i + 1] === 1);
      css(img, "visibility", hidden ? "hidden" : "visible"); if (hidden) return;
      const at = keys(CAMS[i], u); if (phone && L.low && i === 1) at[1] += 26;   // a phone on its side: keep the buttons in view
      const v = view(at); v0 = v;
      css(img, "opacity", on[i].toFixed(3)); css(img, "transform", `translate(${(v.x * v.n).toFixed(2)}px, ${(v.y * v.n).toFixed(2)}px) scale(${v.z.toFixed(4)})`);
    });
    if (v0) {
      const [cx, cy] = keys(POINTER, u); let press = 0; for (const c of CLICKS) press = Math.max(press, 1 - Math.abs(u - c) / .05);
      css(cursor, "opacity", (smooth(u, 7.45, 7.6) * (1 - smooth(u, 8.85, 9.0))).toFixed(3));
      css(cursor, "transform", `translate(${((v0.x + cx * v0.k) * v0.n).toFixed(1)}px, ${((v0.y + cy * v0.k) * v0.n).toFixed(1)}px) scale(${(1.25 - .3 * press) * (phone ? 1 : v0.n / scale)})`);
    }
  }

  let u = 0, last = 0, born = 0, vel = 0, slow = 0, frames = 0, started = false;
  function frameTick(now) {
    requestAnimationFrame(frameTick);
    const dt = Math.min(.05, (now - last) / 1000) || .016, raw = now - last; last = now;
    const tr = take.getBoundingClientRect(), er = end.getBoundingClientRect(), want = -tr.top / (H * PACE);
    if (!started || Math.abs(want - u) > 3) { if (started && want > 0 && want < 18.5) u = want - Math.sign(want - u) * .7; else u = want; started = true; }
    const step = (want - u) * (1 - Math.exp(-dt * 10)); u += step; vel += (clamp(step / dt * .35, -1, 1) - vel) * .12;
    for (const k of [0, 1]) ptr[k] += (aim[k] - ptr[k]) * (1 - Math.exp(-dt * 6)); ptrOn += (ptrWant - ptrOn) * .06;

    const inTake = tr.bottom > 0, endP = (H - er.top) / H;            // endP: 1 when the last scene fills the window
    let st = { a: "calm", b: "calm", t: 0, fall: 0, arc: 0 }, fade = 1, scan = { scan: 0, on: 0 }, clip = [0, 0, 1, 1], clipOn = 0, mood = null, moodAmount = 0;
    if (inTake) {
      captions(u); scan = reading(u); tour(u);
      let i = SCORE.findIndex((s) => u < s[1]); if (i < 0) i = SCORE.length - 1;
      const [from, to, a, b, fall, arc] = SCORE[i]; st = { a, b, t: ramp(u, from, to), fall, arc };
      const d = stage.dpr, B = L.b; clip = [B.x * d, (H - B.y - B.h) * d, (B.x + B.w) * d, (H - B.y) * d]; clipOn = smooth(u, 6.0, 6.2) * (1 - smooth(u, 11.6, 11.95));
      if (u > 6.38) clip = [0, 0, 0, 0];                             // the real window has taken over
      const k = TONES.findLastIndex((t) => u >= t[0]); if (k >= 0 && TONES[k][1]) { const p = TONES[k - 1][1] || TONES[k][1], q = smooth(u, TONES[k][0], TONES[k][0] + .5); mood = TONES[k][1].map((c, m) => c.map((v, n) => mix(p[m][n], v, q) * 1.5)); moodAmount = (k === 1 ? q : 1) * (1 - smooth(u, 11.4, 12)); }
      fade = 1 - .45 * smooth(u, 17.9, 18.6);
    } else if (endP > 0) {
      const t = ramp(endP, .35, 1.6); st = { a: "calm", b: "icon", t, fall: 0, arc: 1.2 };
      const solid = smooth(endP, 1.62, 1.8); fade = mix(.55, 1, smooth(endP, .2, .8)) * (1 - smooth(endP, 1.8, 2.05) * .999);
      css(endIcon, "opacity", solid.toFixed(3)); css(endCopy, "opacity", smooth(endP, 1.5, 1.85).toFixed(3)); css(endCopy, "pointerEvents", endP > 1.6 ? "auto" : "none"); css(endCopy, "transform", `translateY(${((1 - outExpo(ramp(endP, 1.5, 2))) * 50).toFixed(1)}px)`);
    } else fade = .55;

    // The film grows into place; stacked cards step back as the next one covers them.
    const fr = frame.parentElement.getBoundingClientRect();
    if (fr.top < H && fr.bottom > 0) css(frame, "transform", `scale(${mix(.72, 1, smooth(H - fr.top, H * .1, H * 1.0)).toFixed(4)})`);
    const cr = cards.map((c) => c.getBoundingClientRect());
    if (cr[0].top < H && cr[cr.length - 1].bottom > 0) cards.forEach((c, i) => { const nx = cr[i + 1]; css(c, "transform", `scale(${nx ? (1 - .05 * ramp(nx.top, H * .8, 122 + i * 22)).toFixed(4) : 1})`); });

    // While the film plays, leave the graphics to it. Scrolled past, it pauses (unless it's in a window of its own).
    if (!video.paused) {
      if (fr.top < H && fr.bottom > 0) return;
      if (!document.pictureInPictureElement && !document.fullscreenElement && (video.webkitPresentationMode || "inline") === "inline") video.pause();
    }
    stage.draw({ ...st, time: now / 1000, intro: ramp(now, born, born + 2400), vel, pointer: ptr, pointerOn: ptrOn, scan: scan.scan, scanOn: scan.on, fade, clip, clipOn, mood, moodAmount });

    // Slower graphics: draw fewer pixels rather than fewer frames.
    if (raw < 100 && now - born > 4000) { slow += raw > 24 ? 1 : 0; if (++frames === 90) { if (slow > 45 && (stage.quality || 1) > .55) { stage.quality = (stage.quality || 1) * .8; stage.resize(W, H); } slow = frames = 0; } }
  }

  // ---------- Start ----------
  CAMS = root.clientWidth <= 820 ? CLOSE : WIDE;
  layout();
  let size = [W, H];
  addEventListener("resize", () => { const w = root.clientWidth, h = set.offsetHeight; if (w === size[0] && h === size[1]) return; CAMS = w <= 820 ? CLOSE : WIDE; layout(); size = [W, H]; });
  // A control that is off screen can still get focus from the keyboard: bring its scene back.
  $(".hero").addEventListener("focusin", () => { if (u > .5) scrollTo(0, 0); });
  endCopy.addEventListener("focusin", () => { if ((H - end.getBoundingClientRect().top) / H < 2) scrollTo(0, end.offsetTop + H * 1.2); });
  const seen = new IntersectionObserver((es) => es.forEach((e) => { if (e.isIntersecting) { e.target.classList.add("seen"); seen.unobserve(e.target); } }), { rootMargin: "0px 0px -12% 0px" });
  $$("[data-rise]").forEach((el) => seen.observe(el));
  stage.load("assets/cast/").catch(() => {});
  requestAnimationFrame((t) => { born = scrollY > H ? -9999 : t + 150; last = t; frameTick(t); });
  if (/[?&]debug/.test(location.search)) window.__take = { get u() { return u; }, to: (v) => scrollTo(0, take.offsetTop + v * H * PACE), stage, get L() { return L; } };
})();
