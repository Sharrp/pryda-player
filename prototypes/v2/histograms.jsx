// histograms.jsx — three histogram styles for the seek band.

(() => {
  function envelope(x) {
    if (x < 0.04) return 0.16 + x * 5;
    if (x < 0.18) return 0.42 + Math.sin((x - 0.04) * 11) * 0.10;
    if (x < 0.42) return 0.55 + Math.sin((x - 0.18) * 13) * 0.13;
    if (x < 0.52) return 0.40 - (x - 0.42) * 1.6;
    if (x < 0.86) return 0.80 + Math.sin((x - 0.52) * 9) * 0.13;
    return Math.max(0.10, 0.80 - (x - 0.86) * 4.8);
  }
  function makeHeights(N, seed = 7) {
    const out = new Array(N);
    let s = seed;
    const rand = () => { s = (s * 9301 + 49297) % 233280; return s / 233280; };
    for (let i = 0; i < N; i++) {
      const x = i / N;
      out[i] = Math.max(0.06, Math.min(1, envelope(x) * (0.78 + rand() * 0.42)));
    }
    return out;
  }
  window.makeHeights = makeHeights;
})();


/* ------------------------------------------------------------------ */
/*  BLOCKS — chunky vertical blocks, low column count                  */
/* ------------------------------------------------------------------ */
function HistoBlocks({ heights, progress, color, scrubbing }) {
  const SRC = heights.length;
  // Much more granular — easier to find drops
  const N = scrubbing ? 220 : 110;
  const cols = [];
  for (let i = 0; i < N; i++) {
    const t = (i / N) * SRC;
    const a = Math.floor(t);
    const b = Math.min(SRC - 1, a + 1);
    const f = t - a;
    cols.push(heights[a] * (1 - f) + heights[b] * f);
  }
  const headIdx = Math.floor(progress * N);
  return (
    <div className="histo-blocks">
      {cols.map((h, i) => {
        const past = i < headIdx;
        return (
          <div key={i}
               className={`block-bar ${past ? 'past' : ''}`}
               style={{
                 height: `${Math.max(6, h * 100)}%`,
                 background: past ? color : undefined,
               }} />
        );
      })}
    </div>
  );
}


/* ------------------------------------------------------------------ */
/*  PULSE — sparse, breathing vertical bars (cinema-equalizer feel)    */
/* ------------------------------------------------------------------ */
function HistoPulse({ heights, progress, color, scrubbing }) {
  const SRC = heights.length;
  const N = scrubbing ? 80 : 40;
  const cols = [];
  for (let i = 0; i < N; i++) {
    const s = Math.floor((i / N) * SRC);
    const e = Math.floor(((i + 1) / N) * SRC);
    let m = 0;
    for (let j = s; j < e; j++) if (heights[j] > m) m = heights[j];
    cols.push(m);
  }
  const headIdx = Math.floor(progress * N);
  return (
    <div className="histo-pulse">
      {cols.map((h, i) => {
        const past = i < headIdx;
        return (
          <div key={i} className={`pulse-bar ${past ? 'past' : ''}`}
               style={{
                 height: `${h * 100}%`,
                 background: past ? color : undefined,
               }} />
        );
      })}
    </div>
  );
}


/* ------------------------------------------------------------------ */
/*  HATCH — typographic ruler, every Nth tick is major                 */
/* ------------------------------------------------------------------ */
function HistoHatch({ heights, progress, color, scrubbing }) {
  const SRC = heights.length;
  const N = scrubbing ? 120 : 60;
  const cols = [];
  for (let i = 0; i < N; i++) {
    const s = Math.floor((i / N) * SRC);
    const e = Math.floor(((i + 1) / N) * SRC);
    let sum = 0, c = 0;
    for (let j = s; j < e; j++) { sum += heights[j]; c++; }
    cols.push(c ? sum / c : 0);
  }
  const W = 1000, H = 100;
  const headIdx = Math.floor(progress * N);
  const majorEvery = scrubbing ? 10 : 6;
  return (
    <svg className="histo-svg" viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="none">
      <line x1="0" y1={H - 0.5} x2={W} y2={H - 0.5} stroke="rgba(245,241,230,0.16)" strokeWidth="0.5" />
      {cols.map((h, i) => {
        const past = i < headIdx;
        const x = (i / (N - 1)) * W;
        const isMajor = i % majorEvery === 0;
        const top = H - h * (isMajor ? 88 : 50);
        return (
          <line key={i}
                x1={x} y1={H} x2={x} y2={top}
                stroke={past ? color : (isMajor ? 'rgba(245,241,230,0.55)' : 'rgba(245,241,230,0.25)')}
                strokeWidth={isMajor ? 1.2 : 0.6} />
        );
      })}
    </svg>
  );
}

/* ------------------------------------------------------------------ */
/*  DOTS (D2) — dot columns, sparser on scrub                          */
/*  Each column = stack of dots from bottom up to peak.                */
/*  Idle 80 cols, scrub 80 * 2.1 cols (less dense under finger).       */
/* ------------------------------------------------------------------ */
function HistoDots({ heights, progress, color, scrubbing }) {
  const wrapRef = React.useRef(null);
  const [size, setSize] = React.useState({ w: 0, h: 0 });
  React.useEffect(() => {
    if (!wrapRef.current) return undefined;
    const measure = () => {
      const r = wrapRef.current.getBoundingClientRect();
      setSize({ w: r.width, h: r.height });
    };
    measure();
    const ro = new ResizeObserver(measure);
    ro.observe(wrapRef.current);
    return () => ro.disconnect();
  }, []);

  const IDLE_COLS = 80;
  const SCRUB_MULT = 2.1;
  const SRC = heights.length;
  const N = scrubbing ? Math.round(IDLE_COLS * SCRUB_MULT) : IDLE_COLS;
  const cols = [];
  for (let i = 0; i < N; i++) {
    const s = Math.floor((i / N) * SRC);
    const e = Math.floor(((i + 1) / N) * SRC);
    let m = 0;
    for (let j = s; j < e; j++) if (heights[j] > m) m = heights[j];
    cols.push(m);
  }

  const dotStep = 4;
  const W = size.w, H = size.h;
  const maxRows = Math.max(1, Math.floor((H - 4) / dotStep));
  const head = Math.floor(progress * N);
  const dots = [];
  if (W > 0 && H > 0) {
    for (let i = 0; i < N; i++) {
      const past = i < head;
      const x = (i / Math.max(1, N - 1)) * (W - 4) + 2;
      const rows = Math.max(1, Math.round(cols[i] * maxRows));
      for (let j = 0; j < rows; j++) {
        dots.push(
          <div key={`${i}_${j}`}
               className={`dot ${past ? 'past' : ''}`}
               style={{
                 left: x + 'px',
                 bottom: (j * dotStep + 2) + 'px',
                 background: past ? color : undefined,
               }} />
        );
      }
    }
  }
  return <div className="histo-dots" ref={wrapRef}>{dots}</div>;
}


window.HistoBlocks = HistoBlocks;
window.HistoPulse  = HistoPulse;
window.HistoHatch  = HistoHatch;
window.HistoDots   = HistoDots;
