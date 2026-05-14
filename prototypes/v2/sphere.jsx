// sphere.jsx — v2 holosphere.
//
// Mechanic: vertices ("LEDs") are FIXED in 3D. The sphere never rotates as
// geometry. A virtual image rotates inside; each LED samples its color and
// brightness from that rotating image, so the visible pattern sweeps across
// a static grid of points.
//
// Motion:
//   • Continuous smooth rotation around a current axis (no per-beat snap,
//     no epileptic flashes).
//   • Rotation speed = `beatsPerRev` beats per full revolution at given BPM.
//   • Every `beatsPerAxisChange` beats, pick a new random rotation axis;
//     blend from old → new axis smoothly over `axisBlendBeats` beats.
//
// Image:
//   • Brightness from a Lambert pole (one bright "face" of the sphere).
//   • Color varies across the sphere using a secondary axis — gives a
//     two/three-tone gradient that rotates with the bright face. Stays
//     close to monochrome but adds richness like the reference visuals.
//
// Topology:
//   • icosphere (default) — geodesic; subdivision 4 = 2562 LEDs (dense).
//   • fibonacci-nn        — Fibonacci point distribution with K-NN edges.

// ── geometry helpers ────────────────────────────────────────────────────────

function _normalize(v) {
  const n = Math.hypot(v[0], v[1], v[2]) || 1;
  return [v[0] / n, v[1] / n, v[2] / n];
}

function _midpoint(a, b) {
  return _normalize([(a[0] + b[0]) / 2, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2]);
}

function _buildIcosphere(subdivisions) {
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

  for (let s = 0; s < subdivisions; s++) {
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

  const edgeSet = new Set();
  const edges = [];
  for (const [a, b, c] of faces) {
    for (const [i, j] of [[a, b], [b, c], [c, a]]) {
      const key = i < j ? `${i}_${j}` : `${j}_${i}`;
      if (!edgeSet.has(key)) { edgeSet.add(key); edges.push([i, j]); }
    }
  }
  return { verts, edges };
}

function _buildFibonacciNN(N, K) {
  const verts = new Array(N);
  const phi = Math.PI * (Math.sqrt(5) - 1);
  for (let i = 0; i < N; i++) {
    const y = 1 - (i / (N - 1)) * 2;
    const r = Math.sqrt(1 - y * y);
    const t = phi * i;
    verts[i] = [Math.cos(t) * r, y, Math.sin(t) * r];
  }
  const edgeSet = new Set();
  const edges = [];
  const scratch = new Array(N);
  for (let i = 0; i < N; i++) {
    const a = verts[i];
    for (let j = 0; j < N; j++) {
      if (j === i) { scratch[j] = -2; continue; }
      const b = verts[j];
      scratch[j] = a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    }
    const taken = new Array(K).fill(-1);
    for (let k = 0; k < K; k++) {
      let bestI = -1, bestV = -Infinity;
      for (let j = 0; j < N; j++) {
        if (j === i || taken.includes(j)) continue;
        if (scratch[j] > bestV) { bestV = scratch[j]; bestI = j; }
      }
      taken[k] = bestI;
      const key = i < bestI ? `${i}_${bestI}` : `${bestI}_${i}`;
      if (!edgeSet.has(key)) { edgeSet.add(key); edges.push([i, bestI]); }
    }
  }
  return { verts, edges };
}

// 3x3 rotation matrix utilities (column-major flat).
function _identity3() {
  return [1,0,0, 0,1,0, 0,0,1];
}
function _matFromAxisAngle(k, ang) {
  // Rodrigues, k is unit axis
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
      o[r*3+c] =
        A[r*3+0]*B[0*3+c] +
        A[r*3+1]*B[1*3+c] +
        A[r*3+2]*B[2*3+c];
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
  const r = Math.sqrt(1 - u * u);
  return [r * Math.cos(t), u, r * Math.sin(t)];
}

function _slerpAxis(a, b, t) {
  // unit-vector slerp; falls back to nlerp near antipodal.
  const d = Math.max(-1, Math.min(1, a[0]*b[0] + a[1]*b[1] + a[2]*b[2]));
  if (d > 0.9995) {
    return _normalize([
      a[0] + (b[0] - a[0]) * t,
      a[1] + (b[1] - a[1]) * t,
      a[2] + (b[2] - a[2]) * t,
    ]);
  }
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

// ── component ───────────────────────────────────────────────────────────────

function Sphere({
  palette,
  dim = 1,
  scrubbing = false,
  cy = 0.5,
  scale = 1.0,
  topology = 'icosphere',
  subdivision = 4,
  fibN = 3000,
  fibK = 6,
  bpm = 128,
  beatsPerRev = 8,           // continuous rotation: one full turn per N beats
  beatsPerAxisChange = 8,
  axisBlendBeats = 1.5,
  poleSoftness = 2.4,
  edgeAlpha = 0.0,
  ledSize = 1.2,
}) {
  const ref = React.useRef(null);
  const stateRef = React.useRef(null);
  stateRef.current = {
    palette, dim, scrubbing, cy, scale,
    bpm, beatsPerRev, beatsPerAxisChange, axisBlendBeats,
    poleSoftness, edgeAlpha, ledSize,
  };

  const geom = React.useMemo(() => {
    if (topology === 'fibonacci-nn') return _buildFibonacciNN(fibN, fibK);
    return _buildIcosphere(subdivision);
  }, [topology, subdivision, fibN, fibK]);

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
    let M = _identity3();              // accumulated rotation
    let axis = _randomAxis();          // current rotation axis
    let axisFrom = axis, axisTo = axis;
    let beatPhase = 0;                 // continuous beat counter, fractional
    let beatsToNextAxisChange = stateRef.current.beatsPerAxisChange;
    let blendBeatsLeft = 0;            // beats remaining in axis blend
    let last = performance.now();

    function frame(now) {
      const s = stateRef.current;
      const dt = Math.min(64, now - last); // ms
      last = now;
      const beatPeriodMs = 60000 / Math.max(1, s.bpm);
      const dBeat = dt / beatPeriodMs;
      beatPhase += dBeat;

      // Handle axis change scheduling — smooth blend, never snap.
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

      // Apply continuous rotation: ω = 2π / (beatsPerRev) per beat.
      const omegaPerBeat = (2 * Math.PI) / Math.max(0.5, s.beatsPerRev);
      const angle = omegaPerBeat * dBeat;
      const R = _matFromAxisAngle(axis, angle);
      M = _matMul3(R, M);

      // Rotating image basis: pole = +Z under M, side = +X under M.
      const pole = _matApply(M, [0, 0, 1]);
      const side = _matApply(M, [1, 0, 0]);

      ctx.clearRect(0, 0, W, H);

      const ox = W / 2, oy = H * s.cy;
      const sc = baseScale * s.scale;

      // ── halo (steady, no pulse) ─────────────────────────────────────
      const [hr, hg, hb] = s.palette.haloRGB;
      const haloA = 0.18 * s.dim;
      const halo = ctx.createRadialGradient(ox, oy, sc * 0.18, ox, oy, sc * 2.0);
      halo.addColorStop(0,    `rgba(${hr},${hg},${hb},${haloA})`);
      halo.addColorStop(0.45, `rgba(${hr},${hg},${hb},${haloA * 0.28})`);
      halo.addColorStop(1,    `rgba(${hr},${hg},${hb},0)`);
      ctx.fillStyle = halo;
      ctx.fillRect(0, 0, W, H);

      const { verts, edges } = geom;
      const N = verts.length;

      const screenX = new Float32Array(N);
      const screenY = new Float32Array(N);
      const depthZ  = new Float32Array(N);
      const brightA = new Float32Array(N);    // pole brightness, 0..1
      const sideB   = new Float32Array(N);    // -1..1 secondary
      const front   = new Uint8Array(N);

      const soft = Math.max(0.4, s.poleSoftness);
      for (let i = 0; i < N; i++) {
        const p = verts[i];
        const px = p[0], py = p[1], pz = p[2];
        screenX[i] = ox + px * sc;
        screenY[i] = oy - py * sc;
        depthZ[i]  = pz;
        front[i]   = pz > -0.05 ? 1 : 0;

        const a = px*pole[0] + py*pole[1] + pz*pole[2];
        const b = px*side[0] + py*side[1] + pz*side[2];
        const lit = Math.max(0, a);
        brightA[i] = Math.pow(lit, soft);
        sideB[i]   = b;
      }

      // ── edges ────────────────────────────────────────────────────────
      const [c1r, c1g, c1b] = s.palette.dotRGB;        // base / cool
      const [c2r, c2g, c2b] = s.palette.dotRGB2 || s.palette.dotRGB; // warm
      const [c3r, c3g, c3b] = s.palette.dotRGB3 || [255, 255, 255];  // highlight

      const edgeA = Math.max(0, s.edgeAlpha) * s.dim;
      if (edgeA > 0.002) {
        ctx.lineWidth = 0.6 * dpr;
        for (let e = 0; e < edges.length; e++) {
          const [i, j] = edges[e];
          if (!front[i] && !front[j]) continue;
          const b = (brightA[i] + brightA[j]) * 0.5;
          const depth = ((depthZ[i] + depthZ[j]) * 0.5 + 1) * 0.5;
          const a = edgeA * (0.18 + 0.82 * b) * (0.55 + 0.45 * depth);
          if (a < 0.01) continue;
          ctx.strokeStyle = `rgba(${c1r},${c1g},${c1b},${a})`;
          ctx.beginPath();
          ctx.moveTo(screenX[i], screenY[i]);
          ctx.lineTo(screenX[j], screenY[j]);
          ctx.stroke();
        }
      }

      // ── LEDs ────────────────────────────────────────────────────────
      // Color rule per LED:
      //   warm = smoothstep((sideB + 1) / 2)        — left/right gradient
      //   col0 = mix(cool, warm, warm)               — base hue along secondary axis
      //   col  = mix(col0, highlight, brightA^2)     — bright pole trends to highlight
      ctx.globalCompositeOperation = 'lighter';
      for (let i = 0; i < N; i++) {
        const isFront = front[i];
        if (!isFront) continue;        // hide back-hemisphere entirely for "voxel face" effect
        const b = brightA[i];
        const depth = (depthZ[i] + 1) * 0.5;

        const sb = (sideB[i] + 1) * 0.5;
        const w = _smoothstep(sb);                   // warm weight 0..1
        const r0 = c1r * (1 - w) + c2r * w;
        const g0 = c1g * (1 - w) + c2g * w;
        const b0 = c1b * (1 - w) + c2b * w;
        const hi = b * b;                            // highlight weight
        const r = Math.round(r0 * (1 - hi) + c3r * hi);
        const g = Math.round(g0 * (1 - hi) + c3g * hi);
        const bl = Math.round(b0 * (1 - hi) + c3b * hi);

        // Alpha: near-black off-pole so the "face" reads cleanly; bright in pole region.
        const baseA = 0.06 + 0.12 * depth;
        const litA  = 0.95 * b;
        const a = (baseA + litA) * s.dim;
        if (a < 0.012) continue;

        ctx.fillStyle = `rgba(${r},${g},${bl},${a})`;
        const sz = (s.ledSize + b * 1.2) * dpr;
        ctx.fillRect(screenX[i] - sz/2, screenY[i] - sz/2, sz, sz);
      }
      ctx.globalCompositeOperation = 'source-over';

      raf = requestAnimationFrame(frame);
    }
    raf = requestAnimationFrame(frame);

    return () => { cancelAnimationFrame(raf); ro.disconnect(); };
  }, [geom]);

  return <canvas ref={ref} className="sphere-canvas" />;
}

window.Sphere = Sphere;
