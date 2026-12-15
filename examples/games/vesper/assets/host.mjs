// The host only handles DOM events, painting and Web Audio. MoonBit owns game state.
const keys = [
  ["移動", "W A S D", "左スティック"],
  ["視点", "クリック後にマウス / 矢印", "右スティック"],
  ["標的を固定・解除", "Q / 中クリック", "右スティック押込"],
  ["弱攻撃 ・ 連撃", "左クリック / J", "RB"],
  ["強攻撃", "Shift ＋ 左クリック / K", "RT"],
  ["防御 ・ 直前で弾く", "右クリック / L", "LB"],
  ["回避 ・ 長押しで疾走", "Space", "B"],
  ["跳躍", "F", "A"],
  ["戦技 「蒼輪」", "E", "LT"],
  ["琥珀の雫", "R", "X"],
];
const tau = Math.PI * 2;
const serif = '"Hiragino Mincho ProN","Yu Mincho",Georgia,serif';

function hudPainter(canvas) {
  const c = canvas.getContext("2d");
  const gold = "#dfc184",
    pale = "#fff0cd";
  let width, height, scale, oldBoss, oldHp, hitTime, damage;
  function resize() {
    const ratio = Math.min(devicePixelRatio, 2);
    canvas.width = Math.round(innerWidth * ratio);
    canvas.height = Math.round(innerHeight * ratio);
    scale = Math.min(canvas.width / 1120, canvas.height / 680);
    width = canvas.width / scale;
    height = canvas.height / scale;
    c.scale(scale, scale);
  }
  resize();
  addEventListener("resize", resize);
  function line(x, y, a, b, color = gold, w = 1) {
    c.beginPath();
    c.moveTo(x, y);
    c.lineTo(a, b);
    c.strokeStyle = color;
    c.lineWidth = w;
    c.stroke();
  }
  function circle(x, y, r, color, stroke = 0) {
    c.beginPath();
    c.arc(x, y, r, 0, tau);
    if (stroke) {
      c.strokeStyle = color;
      c.lineWidth = stroke;
      c.stroke();
    } else {
      c.fillStyle = color;
      c.fill();
    }
  }
  function text(str, x, y, size, color = pale, align = "center", spacing = 0) {
    c.save();
    c.textAlign = align;
    c.textBaseline = "middle";
    c.letterSpacing = spacing + "px";
    c.font = size + "px " + serif;
    c.fillStyle = color;
    c.shadowColor = "#000";
    c.shadowBlur = 5 * scale;
    c.shadowOffsetY = scale;
    c.fillText(str, x, y);
    c.restore();
  }
  function diamond(x, y, r, color, stroke = 0) {
    c.save();
    c.translate(x, y);
    c.rotate(tau / 8);
    c.fillStyle = color;
    if (stroke) {
      c.strokeStyle = color;
      c.lineWidth = stroke;
      c.strokeRect(-r / 2, -r / 2, r, r);
    } else c.fillRect(-r / 2, -r / 2, r, r);
    c.restore();
  }
  function shade(x, y, w, h, alpha) {
    const g = c.createLinearGradient(x - w / 2, y, x + w / 2, y);
    const color = "rgba(8,9,12," + alpha + ")";
    g.addColorStop(0, "transparent");
    g.addColorStop(0.22, color);
    g.addColorStop(0.78, color);
    g.addColorStop(1, "transparent");
    c.fillStyle = g;
    c.fillRect(x - w / 2, y - h / 2, w, h);
  }
  function rule(x, y, w) {
    for (const d of [-1, 1]) {
      const g = c.createLinearGradient(x, y, x + d * w, y);
      g.addColorStop(0, pale);
      g.addColorStop(1, "transparent");
      line(x + 7 * d, y, x + d * w, y, g);
    }
    diamond(x, y, 6, gold, 1);
    diamond(x, y, 2, pale);
  }
  function bar(x, y, w, h, n, lag, colors) {
    c.fillStyle = "#100d0dc2";
    c.fillRect(x - 2, y - 2, w + 4, h + 4);
    c.strokeStyle = "#bc9c67d6";
    c.lineWidth = 0.78;
    c.strokeRect(x - 1, y - 1, w + 2, h + 2);
    c.fillStyle = "#e1b454";
    c.fillRect(x, y, w * lag, h);
    const g = c.createLinearGradient(x, y, x, y + h);
    g.addColorStop(0, colors[0]);
    g.addColorStop(0.35, colors[1]);
    g.addColorStop(1, colors[2]);
    c.fillStyle = g;
    c.fillRect(x, y, w * n, h);
    c.fillStyle = "#ffedc87a";
    c.fillRect(x, y, Math.max(0, w * n - 1), 0.8);
    diamond(x + w + 2, y + h / 2, h * 0.58, gold, 0.9);
  }
  const red = ["#a63432", "#d04835", "#721819"];
  function sun(x, y, k) {
    c.save();
    c.translate(x, y);
    c.scale(k, k);
    for (let i = 0; i < 24; i++) {
      c.rotate(tau / 24);
      const len = i % 6 === 0 ? 34 : i % 3 === 0 ? 26 : i % 2 === 0 ? 21 : 17;
      line(0, 12, 0, len, i % 2 ? gold : pale, i % 3 === 0 ? 1.5 : 0.8);
      if (i % 3 === 0) diamond(0, 20, 4, gold, 1);
    }
    circle(0, 0, 14, gold, 1.3);
    circle(0, 0, 10, pale, 0.7);
    diamond(0, 0, 9, gold, 1);
    circle(0, 0, 2, pale);
    c.restore();
  }
  function compass(s, x) {
    rule(x, 41, 151);
    for (let i = 0; i < 32; i++) {
      const t = (tau * i) / 32 - s.yaw;
      const dx = Math.atan2(Math.sin(t), Math.cos(t)) * 122;
      if (Math.abs(dx) > 142) continue;
      c.save();
      c.globalAlpha = 1 - Math.max(0, Math.abs(dx) - 104) / 39;
      line(x + dx, 37, x + dx, 44, "#ecdbadbc", 0.72);
      if (i % 8 === 0) text("NESW"[i / 8], x + dx, 27, 13, pale);
      c.restore();
    }
    if (Math.abs(s.bearing) < 1.19 && s.boss > 0) {
      const p = x + s.bearing * 122;
      diamond(p, 51, 9, "#361917");
      diamond(p, 51, 8, "#efae54", 1);
      diamond(p, 51, 4, "#ffab36");
    }
  }
  function item(x, y, kind, dim) {
    c.save();
    c.translate(x, y);
    diamond(0, 0, 43, "#10141ce0");
    diamond(0, 0, 43, "#c6ab77", 1.2);
    diamond(0, 0, 38, "#817051", 0.65);
    if (dim) c.globalAlpha = 0.36;
    switch (kind) {
      case "guard":
        circle(0, 0, 14, "#293641");
        circle(0, 0, 14, gold, 2);
        circle(0, 0, 11, "#9a8258", 0.75);
        sun(0, 0, 0.45);
        break;
      case "sword":
        c.rotate(0.78);
        line(0, 18, 0, -18, gold, 2.8);
        line(0, 6, 0, -17, "#d8effb", 3);
        line(-7, 7, 7, 7, gold, 2);
        diamond(0, 17, 5, gold);
        line(0, 6, 0, -18, "#859ba9", 1);
        break;
      case "flask":
        c.shadowColor = "#ff7011";
        c.shadowBlur = 10 * scale;
        circle(0, 3, 11, "#a4350c");
        circle(0, 3, 11, gold, 1.5);
        circle(0, 4, 7, "#fa8022");
        circle(-2, 2, 4, "#fff3ac");
        line(0, -6, 0, -13, "#875632", 7);
        line(-6, -12, 6, -12, "#ffe898", 2);
        line(-7, 12, 7, 12, gold, 2);
        break;
      case "art":
        c.shadowColor = "#2aeaff";
        c.shadowBlur = 10 * scale;
        circle(0, 0, 12, "#73eaff", 2);
        circle(3, -3, 10, "#b1eeff", 0.8);
        for (let i = 0; i < 4; i++) {
          c.rotate(tau / 4);
          line(0, 0, 0, 16, "#a7f2ff", 1.2);
        }
        diamond(0, 0, 9, "#ccffff");
        break;
    }
    c.restore();
  }
  return function paint(s) {
    const w = width,
      h = height,
      x = w / 2;
    c.clearRect(0, 0, w, h);
    const fade = c.createRadialGradient(
      x,
      h * 0.46,
      h * 0.23,
      x,
      h * 0.46,
      Math.hypot(x, h / 2),
    );
    fade.addColorStop(0, "transparent");
    fade.addColorStop(0.71, "#0b0c190e");
    fade.addColorStop(1, s.hurt ? "#840a07b0" : "#060912ad");
    c.fillStyle = fade;
    c.fillRect(0, 0, w, h);
    oldHp = Math.max(s.hp, (oldHp ?? s.hp) - 1.4);
    if (!s.awake) hitTime = undefined;
    if (oldBoss > s.boss && hitTime !== s.tick) {
      damage = oldBoss - s.boss;
      hitTime = s.tick;
    }
    oldBoss = s.boss;
    shade(100, 57, 540, 80, 0.19);
    bar(66, 34, 278, 12, s.hp / s.max_hp, oldHp / s.max_hp, red);
    bar(66, 52, 187, 8, s.focus / 100, 0, ["#4977ae", "#598ac5", "#203b78"]);
    bar(66, 66, 225, 9, s.stamina / 100, 0, ["#79983e", "#9cb853", "#3c5923"]);
    circle(52, 55, 26, "#211d1a");
    circle(52, 55, 25, "#9e8556", 1.5);
    circle(52, 55, 22, "#4b251d");
    sun(52, 55, 1.02);
    compass(s, x);
    if (!s.awake) {
      text("V E S P E R", w - 31, 35, 13, gold, "right", 2);
      text("夕 鐘 の 庭", w - 31, 62, 21, pale, "right", 2);
      rule(w - 86, 83, 82);
    }
    if (s.locked && s.boss > 0 && s.hp > 0) {
      const a = s.target_x * w,
        b = s.target_y * h;
      circle(a, b, 5.4, "#102030");
      circle(a, b, 3.6, "#f9ffff");
      circle(a, b, 10, "#fff9", 0.9);
      for (const i of [-1, 1]) {
        line(a + i * 8, b, a + i * 14, b, pale);
        line(a, b + i * 8, a, b + i * 14, pale);
      }
    }
    const u = 93,
      y = h - 112;
    item(u, y - 32, "art", s.focus < 25);
    item(u - 34, y + 2, "guard");
    item(u + 34, y + 2, "sword");
    item(u, y + 36, "flask", !s.flasks);
    text(String(s.flasks), u + 18, y + 49, 20);
    text((s.pad ? "X" : "R") + "　琥珀の雫", u, h - 26, 14);
    if (s.awake && s.boss > 0 && s.hp > 0) {
      const bw = Math.min(w * 0.64, w - 385),
        left = x - bw / 2;
      const by = h - 61;
      shade(x, by - 8, bw + 110, 64, 0.36);
      text("鐘守　ヴァルカ", left, by - 17, 19, pale, "left", 2);
      if (s.exposed) text("体 勢 崩 し", x, by - 17, 17, gold);
      if (s.tick - hitTime < 51 && s.tick >= hitTime)
        text(String(damage), left + bw, by - 16, 20, pale, "right");
      bar(left, by, bw, 12, s.boss / s.max_boss, 0, red);
      line(left, by + 18, left + bw, by + 18, "#0009", 4);
      line(left, by + 18, left + (bw * s.poise) / 100, by + 18, gold, 3);
      for (const d of [-1, 1])
        diamond(x + (bw / 2 + 8) * d, by + 6, 12, gold, 1);
    } else if (!s.awake) {
      shade(x, h - 71, 479, 43, 0.69);
      text(
        s.locked
          ? (s.pad ? "左スティック" : "W A S D") + "　 鐘守に近づく"
          : s.pad
            ? "右スティック押込　 標的を固定"
            : "Q　 標的を固定　　 W A S D　 移動",
        x,
        h - 71,
        16,
      );
      rule(x, h - 49, 220);
    }
    if (s.hp > 0 && s.boss > 0)
      text(
        s.pad ? "START　 操作" : "H　 操作",
        w - 31,
        h - 30,
        14,
        pale,
        "right",
        1,
      );
    if (s.paused) {
      c.fillStyle = "#090f16d6";
      c.fillRect(0, 0, w, h);
      text("操 作 指 南", x, 91, 29);
      rule(x, 124, 345);
      for (const [i, row] of keys.entries()) {
        const y = 161 + i * 36;
        text(row[0], x - 229, y, 17, pale, "left");
        text(row[s.pad ? 2 : 1], x + 229, y, 16, gold, "right");
      }
      rule(x, 522, 338);
      text(
        "攻撃直前に防御すると集中力が戻る。金のゲージを満たし、崩れた隙を狙え。",
        x,
        555,
        15,
      );
      text(
        s.pad ? "START　 戻る" : "H / Esc　 戻る　　　 M　 音の切替",
        x,
        607,
        15,
        gold,
      );
    } else if (s.hp <= 0 || s.boss <= 0) {
      shade(x, h / 2, w * 1.6, 166, 0.72);
      text(
        s.hp <= 0 ? "灯 火 消 失" : "夕 鐘 解 放",
        x,
        h / 2 - 18,
        46,
        s.hp <= 0 ? "#ef7255" : gold,
        "center",
        6,
      );
      rule(x, h / 2 + 23, 270);
      text((s.pad ? "A" : "Enter") + "　 再 挑 戦", x, h / 2 + 54, 17);
    }
  };
}

// One short noise source feeds the moving air, armour and strike transients.
// An optional offline context lets the browser test render the same mix to PCM.
export function voices(context) {
  let ctx,
    mix,
    master,
    noise,
    muted = false;
  function enable() {
    if (!ctx) {
      ctx = context ?? new AudioContext({ latencyHint: "interactive" });
      noise = ctx.createBuffer(1, ctx.sampleRate, ctx.sampleRate);
      const data = noise.getChannelData(0);
      for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;

      mix = ctx.createGain();
      master = ctx.createGain();
      const limiter = ctx.createDynamicsCompressor();
      limiter.threshold.value = -10;
      limiter.knee.value = 6;
      limiter.ratio.value = 6;
      limiter.attack.value = 0.002;
      limiter.release.value = 0.11;
      mix.connect(limiter).connect(master).connect(ctx.destination);
      // A dark pair of early reflections from the courtyard walls.
      for (const [time, pan] of [
        [0.046, -0.58],
        [0.089, 0.62],
      ]) {
        const delay = ctx.createDelay(),
          damp = ctx.createBiquadFilter();
        const echo = ctx.createGain(),
          space = ctx.createStereoPanner();
        delay.delayTime.value = time;
        damp.frequency.value = 2400;
        echo.gain.value = 0.15;
        space.pan.value = pan;
        mix
          .connect(delay)
          .connect(damp)
          .connect(echo)
          .connect(space)
          .connect(limiter);
      }
    }
    if (!context && ctx.state === "suspended") ctx.resume().catch(() => {});
  }
  function envelope(source, t, attack, duration, level, pan = 0) {
    const gain = ctx.createGain();
    gain.gain.setValueAtTime(0, t);
    gain.gain.linearRampToValueAtTime(level, t + attack);
    gain.gain.exponentialRampToValueAtTime(0.0001, t + duration);
    source.connect(gain);
    if (pan) {
      const stereo = ctx.createStereoPanner();
      stereo.pan.setValueAtTime(pan, t);
      stereo.pan.linearRampToValueAtTime(-pan, t + attack * 1.8);
      gain.connect(stereo).connect(mix);
    } else gain.connect(mix);
  }
  function tone(f, end, length, volume, delay = 0, type = "sine") {
    const t = ctx.currentTime + delay,
      osc = ctx.createOscillator();
    osc.type = type;
    osc.frequency.setValueAtTime(f, t);
    osc.frequency.exponentialRampToValueAtTime(end, t + length);
    envelope(osc, t, 0.004, length, volume);
    osc.start(t);
    osc.stop(t + length);
  }
  function rush(from, peak, to, attack, length, volume, delay = 0, pan = 0) {
    const t = ctx.currentTime + delay;
    const source = ctx.createBufferSource(),
      filter = ctx.createBiquadFilter();
    source.buffer = noise;
    filter.type = "bandpass";
    filter.Q.value = 0.82;
    filter.frequency.setValueAtTime(from, t);
    filter.frequency.exponentialRampToValueAtTime(peak, t + attack);
    filter.frequency.exponentialRampToValueAtTime(to, t + length);
    source.connect(filter);
    envelope(filter, t, attack, length, volume, pan);
    source.start(t, Math.random() * 0.34, length);
  }

  function sweep(cue) {
    // The release event precedes contact by 100 ms. Peak briefly before it.
    const low = cue === "heave" || cue === "finish";
    const pan = cue === "return" ? -0.52 : low ? 0.13 : 0.52;
    const k =
      (low ? 0.64 : cue === "return" ? 1.14 : 1) *
      (0.96 + Math.random() * 0.08);
    rush(
      220 * k,
      1240 * k,
      98,
      0.078,
      low ? 0.41 : 0.275,
      low ? 0.85 : 0.58,
      0,
      pan,
    );
    rush(730 * k, 4600 * k, 360 * k, 0.055, 0.24, 0.28, 0.026, pan);
    tone(245 * k, 56 * k, 0.186, low ? 0.138 : 0.065, 0.067, "triangle");
    if (cue === "flare") tone(690, 1710, 0.39, 0.056, 0.035);
  }

  function impact(heavy) {
    // Short brittle attack, low body, then inharmonic steel and falling grit.
    const root = (heavy ? 385 : 547) * (0.97 + Math.random() * 0.06);
    rush(5900, 6800, 400, 0.002, 0.085, 0.56);
    rush(930, 1320, 124, 0.006, heavy ? 0.35 : 0.22, 0.74);
    tone(
      heavy ? 123 : 175,
      heavy ? 34 : 53,
      heavy ? 0.51 : 0.28,
      heavy ? 0.54 : 0.31,
    );
    tone(296, 70, 0.18, 0.2, 0.003, "triangle");
    for (const [i, n] of [1, 2.37, 3.82, 6.16, 9.05].entries()) {
      const f = root * n;
      tone(
        f,
        f * 0.973,
        (heavy ? 0.75 : 0.4) / (1 + i * 0.32),
        0.09 / (1 + i * 0.45),
        i * 0.001,
      );
    }
    if (heavy) {
      tone(86, 42, 0.34, 0.23, 0.052);
      for (let i = 0; i < 5; i++) {
        const delay = 0.065 + i * 0.029 + Math.random() * 0.013;
        rush(2900, 4700, 810, 0.002, 0.052, 0.12 / (1 + i * 0.32), delay);
      }
    }
  }
  function sound(s) {
    if (!ctx || muted) return;
    if (s === "draw") {
      rush(330, 1540, 188, 0.11, 0.36, 0.21);
      tone(864, 685, 0.26, 0.036, 0.07);
      tone(156, 73, 0.26, 0.081, 0.09);
    } else if (["swing", "return", "finish", "heave", "flare"].includes(s)) {
      sweep(s);
    } else if (["hit", "heavy", "slam", "hurt", "lose"].includes(s)) {
      impact(s !== "hit" && s !== "hurt");
      if (s === "lose") tone(126, 41, 2, 0.15);
    } else if (["win", "bell", "parry", "heal", "break", "block"].includes(s)) {
      if (s === "parry" || s === "block") {
        rush(3800, 5150, 280, 0.003, 0.23, 0.48);
        tone(196, 69, 0.2, 0.24);
      }
      const base = {
        win: 294,
        bell: 98,
        parry: 637,
        heal: 440,
        break: 147,
        block: 283,
      }[s];
      const len = s === "bell" || s === "win" ? 3 : s === "block" ? 0.22 : 0.9;
      for (const [i, n] of [1, 1.5, 2.01, 2.92, 4.13, 5.74].entries())
        tone(
          base * n,
          base * n * 0.994,
          len / (1 + i * 0.26),
          0.092 / (1 + i * 0.6),
          s === "heal" || s === "win" ? i * 0.077 : 0,
        );
    } else if (s === "windup") tone(64, 124, 0.72, 0.056, 0, "triangle");
    else if (s === "tell") tone(480, 932, 0.125, 0.048);
    else rush(130, 660, 73, 0.065, 0.29, 0.26);
  }
  return {
    enable,
    sound,
    toggle() {
      muted = !muted;
      master?.gain.setTargetAtTime(muted ? 0 : 1, ctx.currentTime, 0.012);
    },
  };
}

export function install(tap, look) {
  const app = document.querySelector("#app"),
    hud = document.createElement("canvas");
  const surface = document.createElement("main");
  surface.dataset.kaguraGameSurface = "true";
  const style = document.createElement("style");
  style.textContent =
    "html,body,main{margin:0!important;width:100%;height:100%;overflow:hidden;background:#10131a}main canvas{position:fixed!important;inset:0!important;width:100vw!important;height:100vh!important;max-width:none!important;max-height:none!important;object-fit:fill!important;outline:0;border:0!important;border-radius:0!important;margin:0!important;padding:0!important;image-rendering:auto!important}";
  hud.style.pointerEvents = "none";
  hud.setAttribute("aria-hidden", "true");
  app.setAttribute("aria-label", "夕鐘の庭　H で操作指南");
  app.tabIndex = 0;
  surface.append(app, hud);
  document.body.replaceChildren(style, surface);
  document.title = "VESPER ｜ 夕鐘の庭";
  const paint = hudPainter(hud),
    audio = voices();
  let state;
  globalThis.vesper = {
    get state() {
      return state;
    },
    sound: audio.sound,
    present(s) {
      state = s;
      paint(s);
      if (s.paused && document.pointerLockElement) document.exitPointerLock();
    },
  };
  addEventListener("keydown", (e) => {
    if (e.repeat || e.metaKey || e.ctrlKey || e.altKey) return;
    audio.enable();
    if (e.code === "KeyM") audio.toggle();
    tap(e.code);
  });
  app.addEventListener("mousedown", (e) => {
    e.preventDefault();
    app.focus();
    audio.enable();
    if (state?.paused || !state?.hp || !state.boss) return;
    tap(e.button === 0 && e.shiftKey ? "StrongClick" : "Mouse" + e.button);
    if (!document.pointerLockElement)
      app.requestPointerLock?.()?.catch(() => {});
  });
  app.addEventListener("auxclick", (e) => e.preventDefault());
  app.addEventListener("contextmenu", (e) => e.preventDefault());
  document.addEventListener("mousemove", (e) => {
    if (document.pointerLockElement === app || e.buttons & 4)
      look(e.movementX, e.movementY);
  });
  addEventListener("blur", () => tap("blur"));
  app.focus({ preventScroll: true });
}
