// sphere.jsx — v2 holosphere.
//
// Two render styles:
//   • pole       — high-density LED grid; a bright "pole" of light sweeps
//                  across them (the original approved look). The sphere
//                  stays static; the image (pole position) rotates inside.
//   • wireframe  — smooth-screen geodesic wireframe: an icosphere mesh
//                  rotates as actual 3D geometry, drawn as thin lines.
//
// Two motion modes (shared):
//   • smooth — continuous rotation, axis re-randomized with slerp blend
//   • pulse  — fast ease-out rotation on each beat, dead-still between

// ── helpers ─────────────────────────────────────────────────────────────────

function _normalize(v) {
  const n = Math.hypot(v[0], v[1], v[2]) || 1;
  return [v[0]/n, v[1]/n, v[2]/n];
}
function _midpoint(a, b) {
  return _normalize([(a[0]+b[0])/2, (a[1]+b[1])/2, (a[2]+b[2])/2]);
}
function _cross(a, b) {
  return [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]];
}
function _identity3() { return [1,0,0, 0,1,0, 0,0,1]; }
function _matFromAxisAngle(k, ang) {
  const c = Math.cos(ang), s = Math.sin(ang), C = 1 - c;
  const x = k[0], y = k[1], z = k[2];
  return [
    c + x*x*C,     x*y*C + z*s,  x*z*C - y*s,
    y*x*C - z*s,   c + y*y*C,    y*z*C + x*s,
    z*x*C + y*s,   z*y*C - x*s,  c + z*z*C,
  ];
}
function _matMul3(A, B) {
  const o = new Array(9);
  for (let r = 0; r < 3; r++) {
    for (let c = 0; c < 3; c++) {
      o[r*3+c] = A[r*3+0]*B[0*3+c] + A[r*3+1]*B[1*3+c] + A[r*3+2]*B[2*3+c];
    }
  }
  return o;
}
function _matApply(M, v) {
  return [
    M[0]*v[0] + M[1]*v[1] + M[2]*v[2],
    M[3]*v[0] + M[4]*v[1] + M[5]*v[2],
    M[6]*v[0] + M[7]*v[1] + M[8]*v[2],
  ];
}
function _randomAxis() {
  const u = Math.random() * 2 - 1;
  const t = Math.random() * Math.PI * 2;
  const r = Math.sqrt(1 - u*u);
  return [r * Math.cos(t), u, r * Math.sin(t)];
}
function _slerpAxis(a, b, t) {
  const d = Math.max(-1, Math.min(1, a[0]*b[0] + a[1]*b[1] + a[2]*b[2]));
  if (d > 0.9995) return _normalize([
    a[0] + (b[0] - a[0]) * t,
    a[1] + (b[1] - a[1]) * t,
    a[2] + (b[2] - a[2]) * t,
  ]);
  const theta = Math.acos(d);
  const s = Math.sin(theta);
  const w1 = Math.sin((1 - t) * theta) / s;
  const w2 = Math.sin(t * theta) / s;
  return _normalize([
    a[0]*w1 + b[0]*w2,
    a[1]*w1 + b[1]*w2,
    a[2]*w1 + b[2]*w2,
  ]);
}
function _smoothstep(x) {
  const c = Math.max(0, Math.min(1, x));
  return c * c * (3 - 2 * c);
}

// Build icosphere geometry (subdivided icosahedron).
function _icosphere(subdiv, wantEdges) {
  const t = (1 + Math.sqrt(5)) / 2;
  let verts = [
    [-1,  t, 0], [ 1,  t, 0], [-1, -t, 0], [ 1, -t, 0],
    [ 0, -1, t], [ 0,  1, t], [ 0, -1,-t], [ 0,  1,-t],
    [ t, 0, -1], [ t, 0,  1], [-t, 0, -1], [-t, 0,  1],
  ].map(_normalize);
  let faces = [
    [0,11,5],[0,5,1],[0,1,7],[0,7,10],[0,10,11],
    [1,5,9],[5,11,4],[11,10,2],[10,7,6],[7,1,8],
    [3,9,4],[3,4,2],[3,2,6],[3,6,8],[3,8,9],
    [4,9,5],[2,4,11],[6,2,10],[8,6,7],[9,8,1],
  ];
  for (let s = 0; s < subdiv; s++) {
    const cache = new Map();
    const mid = (i, j) => {
      const key = i < j ? `${i}_${j}` : `${j}_${i}`;
      if (cache.has(key)) return cache.get(key);
      verts.push(_midpoint(verts[i], verts[j]));
      const idx = verts.length - 1;
      cache.set(key, idx);
      return idx;
    };
    const next = [];
    for (const [a, b, c] of faces) {
      const ab = mid(a, b), bc = mid(b, c), ca = mid(c, a);
      next.push([a, ab, ca], [b, bc, ab], [c, ca, bc], [ab, bc, ca]);
    }
    faces = next;
  }
  if (!wantEdges) return { verts };
  const edgeSet = new Set();
  const edges = [];
  for (const [a, b, c] of faces) {
    for (const [i, j] of [[a, b], [b, c], [c, a]]) {
      const key = i < j ? `${i}_${j}` : `${j}_${i}`;
      if (!edgeSet.has(key)) { edgeSet.add(key); edges.push([i, j]); }
    }
  }
  return { verts, edges, faces };
}

// ── component ───────────────────────────────────────────────────────────────

function Sphere({
  palette,
  dim = 1,
  scrubbing = false,
  cy = 0.5,
  scale = 1.0,
  style = 'wireframe',         // 'pole' | 'wireframe'
  // motion (shared)
  bpm = 128,
  motion = 'pulse',
  beatsPerRev = 8,
  beatsPerAxisChange = 8,
  axisBlendBeats = 1.5,
  pulseStepDeg = 30,
  pulseDurMs = 140,
  // pole-style params
  ledSubdiv = 4,
  poleSoftness = 2.4,
  ledSize = 1.2,
  // wireframe-style params
  meshSubdiv = 1,
  lineWidthPx = 1.0,
  vertexDotPx = 2.0,
}) {
  const ref = React.useRef(null);
  const stateRef = React.useRef(null);
  stateRef.current = {
    palette, dim, scrubbing, cy, scale, style,
    bpm, motion, beatsPerRev, beatsPerAxisChange, axisBlendBeats,
    pulseStepDeg, pulseDurMs,
    poleSoftness, ledSize, lineWidthPx, vertexDotPx,
  };

  const leds = React.useMemo(() => _icosphere(ledSubdiv, false).verts, [ledSubdiv]);
  const mesh = React.useMemo(() => _icosphere(meshSubdiv, true), [meshSubdiv]);

  React.useEffect(() => {
    const canvas = ref.current;
    const ctx = canvas.getContext('2d');
    const dpr = Math.min(devicePixelRatio || 1, 2);
    let W = 0, H = 0, baseScale = 0, raf = 0;

    function resize() {
      const r = canvas.getBoundingClientRect();
      canvas.width  = Math.max(1, Math.round(r.width  * dpr));
      canvas.height = Math.max(1, Math.round(r.height * dpr));
      W = canvas.width; H = canvas.height;
      baseScale = Math.min(W, H) * 0.46;
    }
    resize();
    const ro = new ResizeObserver(resize);
    ro.observe(canvas);

    // Rotation state.
    let committed = _identity3();
    let axis = _randomAxis();
    let axisFrom = axis, axisTo = axis;
    let blendBeatsLeft = 0;
    let beatsToNextAxisChange = stateRef.current.beatsPerAxisChange;
    let last = performance.now();
    let nextBeatAt = last;
    let pulse = null;
    let beatCount = 0;

    function updateMotion(now, s) {
      const dt = Math.min(64, now - last);
      last = now;
      const beatPeriodMs = 60000 / Math.max(1, s.bpm);
      const dBeat = dt / beatPeriodMs;
      let M;
      if (s.motion === 'pulse') {
        while (now >= nextBeatAt) {
          if (pulse) {
            committed = _matMul3(_matFromAxisAngle(pulse.axis, pulse.stepRad), committed);
            pulse = null;
          }
          if (beatCount % Math.max(1, s.beatsPerAxisChange) === 0) {
            axis = _randomAxis();
          }
          const stepRad = (s.pulseStepDeg * Math.PI) / 180;
          pulse = { axis: axis.slice(), startMs: nextBeatAt,
                    durMs: Math.max(20, s.pulseDurMs), stepRad };
          beatCount += 1;
          nextBeatAt += beatPeriodMs;
        }
        if (pulse) {
          const t = Math.max(0, Math.min(1, (now - pulse.startMs) / pulse.durMs));
          const ease = 1 - Math.pow(1 - t, 5);
          if (t >= 1) {
            committed = _matMul3(_matFromAxisAngle(pulse.axis, pulse.stepRad), committed);
            pulse = null;
            M = committed;
          } else {
            M = _matMul3(_matFromAxisAngle(pulse.axis, ease * pulse.stepRad), committed);
          }
        } else {
          M = committed;
        }
      } else {
        beatsToNextAxisChange -= dBeat;
        if (beatsToNextAxisChange <= 0) {
          axisFrom = axis;
          axisTo = _randomAxis();
          blendBeatsLeft = Math.max(0.001, s.axisBlendBeats);
          beatsToNextAxisChange += Math.max(1, s.beatsPerAxisChange);
        }
        if (blendBeatsLeft > 0) {
          const total = Math.max(0.001, s.axisBlendBeats);
          const t = 1 - Math.max(0, blendBeatsLeft / total);
          axis = _slerpAxis(axisFrom, axisTo, _smoothstep(t));
          blendBeatsLeft -= dBeat;
          if (blendBeatsLeft <= 0) axis = axisTo;
        }
        const omegaPerBeat = (2 * Math.PI) / Math.max(0.5, s.beatsPerRev);
        committed = _matMul3(_matFromAxisAngle(axis, omegaPerBeat * dBeat), committed);
        M = committed;
      }
      return M;
    }

    function drawHalo(s, ox, oy, sc) {
      const [hr, hg, hb] = s.palette.haloRGB;
      const haloA = 0.16 * s.dim;
      const halo = ctx.createRadialGradient(ox, oy, sc * 0.18, ox, oy, sc * 2.0);
      halo.addColorStop(0,    `rgba(${hr},${hg},${hb},${haloA})`);
      halo.addColorStop(0.45, `rgba(${hr},${hg},${hb},${haloA * 0.28})`);
      halo.addColorStop(1,    `rgba(${hr},${hg},${hb},0)`);
      ctx.fillStyle = halo;
      ctx.fillRect(0, 0, W, H);
    }

    // ── style: pole — LED grid, bright Lambert pole sweeps across ─────────
    function renderPole(M, s, ox, oy, sc) {
      const pole = _matApply(M, [0, 0, 1]);
      const side = _matApply(M, [1, 0, 0]);
      const [c1r, c1g, c1b] = s.palette.dotRGB;
      const [c2r, c2g, c2b] = s.palette.dotRGB2 || s.palette.dotRGB;
      const [c3r, c3g, c3b] = s.palette.dotRGB3 || [255, 255, 255];
      const soft = Math.max(0.4, s.poleSoftness);

      ctx.globalCompositeOperation = 'lighter';
      const N = leds.length;
      for (let i = 0; i < N; i++) {
        const p = leds[i];
        const px = p[0], py = p[1], pz = p[2];
        if (pz < -0.05) continue;
        const depth = (pz + 1) * 0.5;

        const a = px*pole[0] + py*pole[1] + pz*pole[2];
        const b = px*side[0] + py*side[1] + pz*side[2];
        const lit = Math.max(0, a);
        const bright = Math.pow(lit, soft);

        const w = _smoothstep((b + 1) * 0.5);
        const r0 = c1r * (1 - w) + c2r * w;
        const g0 = c1g * (1 - w) + c2g * w;
        const b0 = c1b * (1 - w) + c2b * w;
        const hi = bright * bright;
        const r = Math.round(r0 * (1 - hi) + c3r * hi);
        const g = Math.round(g0 * (1 - hi) + c3g * hi);
        const bl = Math.round(b0 * (1 - hi) + c3b * hi);

        const baseA = 0.06 + 0.12 * depth;
        const litA  = 0.95 * bright;
        const alpha = (baseA + litA) * s.dim;
        if (alpha < 0.012) continue;
        ctx.fillStyle = `rgba(${r},${g},${bl},${alpha})`;
        const sz = (s.ledSize + bright * 1.2) * dpr;
        ctx.fillRect(ox + px * sc - sz/2, oy - py * sc - sz/2, sz, sz);
      }
      ctx.globalCompositeOperation = 'source-over';
    }

    // ── style: wireframe — smooth-screen icosphere lines + vertex dots ────
    function renderWireframe(M, s, ox, oy, sc) {
      const verts = mesh.verts;
      const edges = mesh.edges;
      const N = verts.length;
      const rot = new Array(N);
      for (let i = 0; i < N; i++) rot[i] = _matApply(M, verts[i]);

      const [c1r, c1g, c1b] = s.palette.dotRGB2 || s.palette.dotRGB;
      const [c3r, c3g, c3b] = s.palette.dotRGB3 || [255, 255, 255];

      // Edges: front bright, back faint (the reference shows back lines as
      // faint shadows behind the sphere, like looking through glass).
      ctx.lineCap = 'round';
      ctx.lineWidth = s.lineWidthPx * dpr;
      for (const [i, j] of edges) {
        const a = rot[i], b = rot[j];
        const avgZ = (a[2] + b[2]) * 0.5;
        const front = (avgZ + 1) * 0.5;             // 0..1
        const fade  = _smoothstep(front);
        // bright in front, faint behind — but visible.
        const alpha = (0.10 + 0.85 * fade) * s.dim;
        // Color trends toward highlight on the front edges.
        const r = Math.round(c1r * (1 - fade) + c3r * fade);
        const g = Math.round(c1g * (1 - fade) + c3g * fade);
        const bl = Math.round(c1b * (1 - fade) + c3b * fade);
        ctx.strokeStyle = `rgba(${r},${g},${bl},${alpha})`;
        ctx.beginPath();
        ctx.moveTo(ox + a[0] * sc, oy - a[1] * sc);
        ctx.lineTo(ox + b[0] * sc, oy - b[1] * sc);
        ctx.stroke();
      }

      // Vertex nodes — small dots where edges meet.
      if (s.vertexDotPx > 0.05) {
        for (let i = 0; i < N; i++) {
          const v = rot[i];
          const front = (v[2] + 1) * 0.5;
          const fade  = _smoothstep(front);
          const alpha = (0.18 + 0.78 * fade) * s.dim;
          if (alpha < 0.04) continue;
          const r = Math.round(c1r * (1 - fade) + c3r * fade);
          const g = Math.round(c1g * (1 - fade) + c3g * fade);
          const bl = Math.round(c1b * (1 - fade) + c3b * fade);
          ctx.fillStyle = `rgba(${r},${g},${bl},${alpha})`;
          const sz = s.vertexDotPx * (0.7 + 0.6 * fade) * dpr;
          ctx.beginPath();
          ctx.arc(ox + v[0] * sc, oy - v[1] * sc, sz * 0.5, 0, Math.PI * 2);
          ctx.fill();
        }
      }
    }

    function frame(now) {
      const s = stateRef.current;
      const M = updateMotion(now, s);
      ctx.clearRect(0, 0, W, H);
      const ox = W / 2, oy = H * s.cy;
      const sc = baseScale * s.scale;
      drawHalo(s, ox, oy, sc);
      if (s.style === 'pole') renderPole(M, s, ox, oy, sc);
      else renderWireframe(M, s, ox, oy, sc);
      raf = requestAnimationFrame(frame);
    }
    raf = requestAnimationFrame(frame);

    return () => { cancelAnimationFrame(raf); ro.disconnect(); };
  }, [leds, mesh]);

  return <canvas ref={ref} className="sphere-canvas" />;
}

window.Sphere = Sphere;
