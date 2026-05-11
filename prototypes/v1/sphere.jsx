// sphere.jsx — dot-rendered sphere with multiple visual modes.
//
// Modes:
//   pure    — clean dot sphere, soft halo
//   glow    — heavier bloom, brighter additive points, larger dots
//   scatter — outer particle cloud drifts outward + back (breathing)
//   warp    — mesh distortion: lobes pinch in/out, fabric-like
//
// Palette uses two dot colors interpolated by latitude — gives multi-hue
// shows their characteristic 2-tone feel even on a "monochromatic" run.

function Sphere({ palette, mode = 'pure', dim, scrubbing, cy = 0.5, scale = 1.0 }) {
  const ref = React.useRef(null);
  const stateRef = React.useRef({ palette, mode, dim, scrubbing, cy, scale });
  stateRef.current = { palette, mode, dim, scrubbing, cy, scale };

  React.useEffect(() => {
    const canvas = ref.current;
    const ctx = canvas.getContext('2d');
    let W = 0, H = 0, baseScale = 0, raf = 0;
    const dpr = Math.min(devicePixelRatio || 1, 2);

    function resize() {
      const r = canvas.getBoundingClientRect();
      canvas.width  = Math.max(1, Math.round(r.width  * dpr));
      canvas.height = Math.max(1, Math.round(r.height * dpr));
      W = canvas.width; H = canvas.height;
      // bigger: sphere dominates
      baseScale = Math.min(W, H) * 0.46;
    }
    resize();
    const ro = new ResizeObserver(resize);
    ro.observe(canvas);

    // Fibonacci sphere distribution
    const N = 2200;
    const pts = new Array(N);
    const phi = Math.PI * (Math.sqrt(5) - 1);
    for (let i = 0; i < N; i++) {
      const y = 1 - (i / (N - 1)) * 2;
      const r = Math.sqrt(1 - y * y);
      const t = phi * i;
      pts[i] = {
        x: Math.cos(t) * r, y, z: Math.sin(t) * r,
        ph: Math.random() * Math.PI * 2,
        // scatter offset: how far this point can drift outward in scatter mode
        sc: 0.18 + Math.random() * 0.35,
      };
    }

    let yaw = Math.random() * Math.PI * 2;
    const pitch = -0.16;
    let last = performance.now();

    function frame(now) {
      const dt = Math.min(48, now - last); last = now;
      const s = stateRef.current;
      const speed = s.scrubbing ? 0.00018 : 0.00032;
      yaw += dt * speed;

      const cy = Math.cos(yaw), sy = Math.sin(yaw);
      const cp = Math.cos(pitch), sp = Math.sin(pitch);

      ctx.clearRect(0, 0, W, H);

      const ox = W / 2, oy = H * s.cy;
      const scale = baseScale * s.scale;

      // ---- halo ----
      const [hr, hg, hb] = s.palette.haloRGB;
      const haloIntensity =
        s.mode === 'glow' ? 0.42 :
        s.mode === 'scatter' ? 0.32 :
        s.mode === 'warp' ? 0.30 : 0.22;
      const halo = ctx.createRadialGradient(ox, oy, scale * 0.15, ox, oy, scale * 2.0);
      halo.addColorStop(0,    `rgba(${hr},${hg},${hb},${haloIntensity * s.dim})`);
      halo.addColorStop(0.45, `rgba(${hr},${hg},${hb},${haloIntensity * 0.28 * s.dim})`);
      halo.addColorStop(1,    `rgba(${hr},${hg},${hb},0)`);
      ctx.fillStyle = halo;
      ctx.fillRect(0, 0, W, H);

      // ---- points ----
      const [c1r, c1g, c1b] = s.palette.dotRGB;
      const [c2r, c2g, c2b] = s.palette.dotRGB2 || s.palette.dotRGB;
      const phase = now * 0.0012;
      const breathing = (Math.sin(now * 0.0006) + 1) * 0.5; // 0..1

      // composite mode for glow — additive feel
      if (s.mode === 'glow') ctx.globalCompositeOperation = 'lighter';
      else ctx.globalCompositeOperation = 'source-over';

      for (let i = 0; i < N; i++) {
        const p = pts[i];

        // ---- positional modulation per mode ----
        let px = p.x, py = p.y, pz = p.z;

        if (s.mode === 'warp') {
          // mesh-warp: pinch/lobe based on yaw and latitude
          const lob = 0.18 * Math.sin(yaw * 1.3 + p.y * 3.1) * (1 - p.y * p.y);
          const r = Math.sqrt(p.x * p.x + p.z * p.z);
          if (r > 0.001) {
            const k = 1 + lob;
            px = p.x * k;
            pz = p.z * k;
          }
        }

        // rotate
        const x1 = px * cy + pz * sy;
        const z1 = -px * sy + pz * cy;
        const y2 = py * cp - z1 * sp;
        const z2 = py * sp + z1 * cp;

        // scatter — push some points out radially based on breath + per-point ratio
        let scatterMul = 1;
        if (s.mode === 'scatter') {
          // ~30% of points drift outward
          if (i % 3 === 0) {
            scatterMul = 1 + (0.08 + 0.16 * breathing) * p.sc;
          }
        }

        const front = z2 > -0.05;
        const depth = (z2 + 1.2) / 2.2;
        const twinkle = 0.85 + 0.15 * Math.sin(phase + p.ph);

        // base alpha
        let a = (front ? 0.20 + depth * 0.55 : 0.05 + depth * 0.08) * twinkle * s.dim;
        if (s.mode === 'glow') a *= 0.85;
        if (s.mode === 'scatter' && i % 3 === 0 && !front) a *= 1.5;

        // interpolate dot color by latitude (py) — gives 2-tone feel
        const mix = (py + 1) * 0.5; // 0..1 from south to north
        const r2 = Math.round(c1r * (1 - mix) + c2r * mix);
        const g2 = Math.round(c1g * (1 - mix) + c2g * mix);
        const b2 = Math.round(c1b * (1 - mix) + c2b * mix);

        ctx.fillStyle = `rgba(${r2},${g2},${b2},${a})`;

        let sz =
          s.mode === 'glow' ? (1.4 + depth * 1.8) :
          s.mode === 'warp' ? (1.1 + depth * 1.5) :
                              (1.1 + depth * 1.4);
        sz *= dpr;

        const sx = ox + x1 * scale * scatterMul;
        const syp = oy + y2 * scale * scatterMul;
        ctx.fillRect(sx - sz / 2, syp - sz / 2, sz, sz);
      }

      ctx.globalCompositeOperation = 'source-over';
      raf = requestAnimationFrame(frame);
    }
    raf = requestAnimationFrame(frame);

    return () => { cancelAnimationFrame(raf); ro.disconnect(); };
  }, []);

  return <canvas ref={ref} className="sphere-canvas" />;
}

window.Sphere = Sphere;
