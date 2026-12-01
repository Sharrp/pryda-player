// player.jsx — Player for Pryda lovers main playback screen.

const TWEAK_DEFAULTS = /*EDITMODE-BEGIN*/{
  "iconStyle":  "thin",
  "palette":    "holosphere",
  "sphere":     "glow",
  "track":      "holo",
  "sphereCy":   0.5,
  "sphereScale": 1.0
}/*EDITMODE-END*/;

/* ───────────────────── tracks ───────────────────── */

const TRACKS = {
  holo: {
    source: "ER28 / 07", breadcrumb: "MIXES · ER28",
    artist: "Eric Prydz", title: "HOLO Ultra 2023 ID2",
    total: 406, pos: 134,
  },
  pryda: {
    source: "Pryda 10", breadcrumb: "RELEASED · PRYDA",
    artist: "Pryda", title: "Choo",
    total: 462, pos: 88,
  },
  cirezd: {
    source: "Mouseville", breadcrumb: "RELEASED · CIREZ D",
    artist: "Cirez D", title: "On Off",
    total: 372, pos: 211,
  },
};

/* ───────────────────── palettes ───────────────────── */

const PALETTES = {
  holosphere: {
    label: "Holosphere",
    accent:  "#dfeeff",
    accent2: "#5a90c8",
    haloRGB: [70, 130, 220],
    dotRGB:  [180, 220, 255],
    dotRGB2: [230, 240, 255],
  },
  mirage: {
    label: "Mirage",
    accent:  "#ff5566",
    accent2: "#6080ff",
    haloRGB: [220, 40, 70],
    dotRGB:  [255, 90, 110],
    dotRGB2: [110, 140, 255],
  },
  aqua: {
    label: "Aqua",
    accent:  "#b9f3e8",
    accent2: "#4ecbb6",
    haloRGB: [60, 200, 200],
    dotRGB:  [180, 230, 240],
    dotRGB2: [240, 255, 250],
  },
  cinder: {
    label: "Cinder",
    accent:  "#ffb350",
    accent2: "#ff5a2e",
    haloRGB: [240, 100, 30],
    dotRGB:  [255, 200, 120],
    dotRGB2: [255, 90, 50],
  },
  mono: {
    label: "Mono",
    accent:  "#f5f1e6",
    accent2: "#a8a59a",
    haloRGB: [180, 180, 180],
    dotRGB:  [230, 230, 230],
    dotRGB2: [255, 255, 255],
  },
};

const FONT = {
  title: '"Space Grotesk", "Inter", system-ui, sans-serif',
  meta:  '"JetBrains Mono", ui-monospace, monospace',
};

/* ───────────────────── icon sets ─────────────────────
   Five visual treatments of the same five actions (30S · PREV · PLAY · NEXT · MORE).
   Each set keeps the same SVG viewBox so swapping is seamless. */

const ICON_SETS = {
  // (1) thin — hairline 1.2px linework, geometric
  thin: {
    back30: (p) => <svg viewBox="0 0 28 28" fill="none" stroke="currentColor" strokeWidth="1.2" strokeLinecap="round" strokeLinejoin="round" {...p}>
      <path d="M5 14a9 9 0 1 0 2.7-6.5"/><path d="M5 5v5h5"/>
      <text x="15" y="17" fontSize="7" fontFamily="ui-monospace, monospace" fill="currentColor" stroke="none" textAnchor="middle">30</text>
    </svg>,
    prev: (p) => <svg viewBox="0 0 28 28" fill="none" stroke="currentColor" strokeWidth="1.2" strokeLinecap="round" strokeLinejoin="round" {...p}>
      <path d="M22 6 10 14l12 8z"/><path d="M6 6v16"/>
    </svg>,
    play: (p) => <svg viewBox="0 0 28 28" fill="none" stroke="currentColor" strokeWidth="1.2" strokeLinecap="round" strokeLinejoin="round" {...p}>
      <path d="M8 5v18l16-9z"/>
    </svg>,
    pause: (p) => <svg viewBox="0 0 28 28" fill="none" stroke="currentColor" strokeWidth="1.2" strokeLinejoin="round" {...p}>
      <rect x="7" y="5" width="5" height="18" rx="0.6"/><rect x="16" y="5" width="5" height="18" rx="0.6"/>
    </svg>,
    next: (p) => <svg viewBox="0 0 28 28" fill="none" stroke="currentColor" strokeWidth="1.2" strokeLinecap="round" strokeLinejoin="round" {...p}>
      <path d="m6 6 12 8-12 8z"/><path d="M22 6v16"/>
    </svg>,
    more: (p) => <svg viewBox="0 0 28 28" fill="none" stroke="currentColor" strokeWidth="1.2" {...p}>
      <circle cx="6" cy="14" r="1.2"/><circle cx="14" cy="14" r="1.2"/><circle cx="22" cy="14" r="1.2"/>
    </svg>,
  },

  // (2) solid — chunky filled forms, no outlines
  solid: {
    back30: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <path d="M14 5a9 9 0 1 1-8.5 6h2.1A7 7 0 1 0 14 7v3l-5-4 5-4z"/>
      <text x="15" y="20" fontSize="7.5" fontFamily="ui-monospace, monospace" fontWeight="700" fill="currentColor" textAnchor="middle">30</text>
    </svg>,
    prev: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <path d="M22 5 10 14l12 9z"/><rect x="5" y="5" width="3" height="18"/>
    </svg>,
    play: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <path d="M7 4v20l18-10z"/>
    </svg>,
    pause: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <rect x="6" y="4" width="6" height="20"/><rect x="16" y="4" width="6" height="20"/>
    </svg>,
    next: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <path d="m6 5 12 9-12 9z"/><rect x="20" y="5" width="3" height="18"/>
    </svg>,
    more: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <circle cx="6" cy="14" r="2"/><circle cx="14" cy="14" r="2"/><circle cx="22" cy="14" r="2"/>
    </svg>,
  },

  // (3) squared — orthogonal hardware-button glyphs, no rounded joins
  squared: {
    back30: (p) => <svg viewBox="0 0 28 28" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinecap="square" strokeLinejoin="miter" {...p}>
      <rect x="3" y="3" width="22" height="22"/><path d="M9 14h10M9 14l3-3M9 14l3 3"/>
      <text x="19" y="20" fontSize="6" fontFamily="ui-monospace, monospace" fill="currentColor" stroke="none" textAnchor="middle">30</text>
    </svg>,
    prev: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <path d="M21 5h-1L10 13V5H5v18h5v-8l10 8h1z"/>
    </svg>,
    play: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <path d="M6 4h3l13 10-13 10H6z"/>
    </svg>,
    pause: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <rect x="5" y="4" width="7" height="20"/><rect x="16" y="4" width="7" height="20"/>
    </svg>,
    next: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <path d="M7 5h1l10 8V5h5v18h-5v-8L8 23H7z"/>
    </svg>,
    more: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <rect x="4" y="12" width="4" height="4"/><rect x="12" y="12" width="4" height="4"/><rect x="20" y="12" width="4" height="4"/>
    </svg>,
  },

  // (4) duotone — outline + interior accent fill (engineering schematic feel)
  duotone: {
    back30: (p) => <svg viewBox="0 0 28 28" fill="none" {...p}>
      <path d="M5 14a9 9 0 1 0 2.7-6.5" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round"/>
      <path d="M5 5v5h5" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round"/>
      <circle cx="14" cy="14" r="6" fill="currentColor" opacity="0.18"/>
      <text x="14" y="17" fontSize="7" fontWeight="600" fontFamily="ui-monospace, monospace" fill="currentColor" textAnchor="middle">30</text>
    </svg>,
    prev: (p) => <svg viewBox="0 0 28 28" {...p}>
      <path d="M22 5 10 14l12 9z" fill="currentColor" opacity="0.25" stroke="currentColor" strokeWidth="1.4" strokeLinejoin="round"/>
      <rect x="5" y="5" width="3" height="18" fill="currentColor"/>
    </svg>,
    play: (p) => <svg viewBox="0 0 28 28" {...p}>
      <path d="M7 4v20l18-10z" fill="currentColor" opacity="0.22" stroke="currentColor" strokeWidth="1.4" strokeLinejoin="round"/>
      <path d="M10 9v10l8-5z" fill="currentColor"/>
    </svg>,
    pause: (p) => <svg viewBox="0 0 28 28" {...p}>
      <rect x="6" y="4" width="6" height="20" fill="currentColor" opacity="0.25" stroke="currentColor" strokeWidth="1.4"/>
      <rect x="16" y="4" width="6" height="20" fill="currentColor" opacity="0.25" stroke="currentColor" strokeWidth="1.4"/>
    </svg>,
    next: (p) => <svg viewBox="0 0 28 28" {...p}>
      <path d="m6 5 12 9-12 9z" fill="currentColor" opacity="0.25" stroke="currentColor" strokeWidth="1.4" strokeLinejoin="round"/>
      <rect x="20" y="5" width="3" height="18" fill="currentColor"/>
    </svg>,
    more: (p) => <svg viewBox="0 0 28 28" {...p}>
      <circle cx="6"  cy="14" r="2.2" fill="currentColor" opacity="0.25" stroke="currentColor" strokeWidth="1.2"/>
      <circle cx="14" cy="14" r="2.2" fill="currentColor"/>
      <circle cx="22" cy="14" r="2.2" fill="currentColor" opacity="0.25" stroke="currentColor" strokeWidth="1.2"/>
    </svg>,
  },

  // (5) glyph — typographic / symbolic, drawn from unicode-like primitives
  glyph: {
    back30: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <text x="14" y="20" fontSize="22" fontFamily="ui-monospace, monospace" fontWeight="600" textAnchor="middle">↺</text>
      <text x="14" y="11" fontSize="6" fontFamily="ui-monospace, monospace" fontWeight="700" textAnchor="middle">30</text>
    </svg>,
    prev: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <text x="14" y="22" fontSize="22" fontFamily="ui-monospace, monospace" textAnchor="middle">⏮</text>
    </svg>,
    play: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <text x="14" y="22" fontSize="22" fontFamily="ui-monospace, monospace" textAnchor="middle">▶</text>
    </svg>,
    pause: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <text x="14" y="22" fontSize="22" fontFamily="ui-monospace, monospace" textAnchor="middle">❘❘</text>
    </svg>,
    next: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <text x="14" y="22" fontSize="22" fontFamily="ui-monospace, monospace" textAnchor="middle">⏭</text>
    </svg>,
    more: (p) => <svg viewBox="0 0 28 28" fill="currentColor" {...p}>
      <text x="14" y="22" fontSize="22" fontFamily="ui-monospace, monospace" fontWeight="700" textAnchor="middle">···</text>
    </svg>,
  },
};

const Chevron = (p) => <svg viewBox="0 0 24 24" {...p}><path d="M6 9l6 6 6-6" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round" strokeLinejoin="round"/></svg>;
const QueueIcon = (p) => <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round" {...p}><path d="M4 7h12M4 12h12M4 17h8"/><path d="M19 14l3 3-3 3"/></svg>;

const fmt = (s) => {
  s = Math.max(0, Math.floor(s));
  const m = Math.floor(s / 60), r = s % 60;
  return `${m}:${String(r).padStart(2, '0')}`;
};


/* ───────────────────── PLAYER ───────────────────── */

function Player() {
  const [t, setTweak] = useTweaks(TWEAK_DEFAULTS);
  const track   = TRACKS[t.track]     || TRACKS.holo;
  const palette = PALETTES[t.palette] || PALETTES.holosphere;

  const [pos, setPos]         = React.useState(track.pos);
  const [playing, setPlaying] = React.useState(true);
  const [scrubbing, setScrub] = React.useState(false);

  React.useEffect(() => { setPos(track.pos); }, [t.track]);
  React.useEffect(() => {
    if (!playing || scrubbing) return;
    const id = setInterval(() => setPos(p => (p + 1) % track.total), 1000);
    return () => clearInterval(id);
  }, [playing, scrubbing, track.total]);

  const heights = React.useMemo(
    () => window.makeHeights(360, t.track.charCodeAt(0) * 11 + 3),
    [t.track]
  );

  const dimSphere = scrubbing ? 0.40 : 1.0;
  const dimChrome = scrubbing ? 0.32 : 1.0;

  return (
    <div className={`player ${scrubbing ? 'scrub' : ''}`}
         style={{
           '--accent':  palette.accent,
           '--accent2': palette.accent2,
           '--font-title': FONT.title,
           '--font-meta':  FONT.meta,
         }}>

      <div className="sphere-layer" style={{ opacity: dimSphere }}>
        <Sphere palette={palette} mode={t.sphere}
                dim={dimSphere} scrubbing={scrubbing}
                cy={t.sphereCy} scale={t.sphereScale} />
      </div>
      <div className="vignette" aria-hidden />

      <header className="topbar" style={{ opacity: dimChrome }}>
        <button className="iconbtn" aria-label="Minimize">
          <Chevron style={{ width: 22, height: 22 }} />
        </button>
        <div className="breadcrumb" style={{ fontFamily: FONT.meta }}>
          {track.breadcrumb}
        </div>
        <button className="iconbtn" aria-label="Queue">
          <QueueIcon style={{ width: 18, height: 18 }} />
        </button>
      </header>

      <div className="title-block" style={{ opacity: dimChrome }}>
        <div className="meta-line" style={{ fontFamily: FONT.meta }}>
          {track.artist} · {track.source}
        </div>
        <h1 className="title">{track.title}</h1>
      </div>

      <div className="bottom-stack">
        <SeekBand
          heights={heights}
          pos={pos}
          total={track.total}
          accent={palette.accent}
          accent2={palette.accent2}
          scrubbing={scrubbing}
          setScrub={setScrub}
          setPos={setPos}
        />
        <Controls
          iconStyle={t.iconStyle}
          playing={playing}
          togglePlay={() => setPlaying(p => !p)}
          scrubbing={scrubbing}
        />
      </div>

      <TweaksUI t={t} setTweak={setTweak} />
    </div>
  );
}


/* ───────────────────── SEEK BAND ───────────────────── */

function SeekBand({ heights, pos, total, accent, accent2,
                    scrubbing, setScrub, setPos }) {
  const ZOOM = 3;
  const histoRef  = React.useRef(null);
  const lockedRef = React.useRef(0);
  const [W, setW] = React.useState(0);
  const [labelEdge, setLabelEdge] = React.useState('mid');

  React.useEffect(() => {
    const measure = () => histoRef.current && setW(histoRef.current.clientWidth);
    measure();
    const ro = new ResizeObserver(measure);
    if (histoRef.current) ro.observe(histoRef.current);
    return () => ro.disconnect();
  }, []);

  const progress = pos / total;
  const Z = scrubbing ? ZOOM : 1;
  const T = scrubbing ? lockedRef.current : 0;
  const phx = progress * W * Z + T;

  React.useEffect(() => {
    if (!W) return;
    const half = scrubbing ? 40 : 22;
    if (phx < half + 6) setLabelEdge('left');
    else if (phx > W - half - 6) setLabelEdge('right');
    else setLabelEdge('mid');
  }, [phx, W, scrubbing]);

  function onDown(e) {
    if (!histoRef.current) return;
    histoRef.current.setPointerCapture?.(e.pointerId);
    const r = histoRef.current.getBoundingClientRect();
    const x = Math.max(0, Math.min(r.width, e.clientX - r.left));
    lockedRef.current = x * (1 - ZOOM);
    setScrub(true);
    setPos((x / r.width) * total);
  }
  function onMove(e) {
    if (!scrubbing || !histoRef.current) return;
    const r = histoRef.current.getBoundingClientRect();
    const x = e.clientX - r.left;
    let np = ((x - lockedRef.current) / (r.width * ZOOM)) * total;
    np = Math.max(0, Math.min(total, np));
    setPos(np);
  }
  function onUp() { setTimeout(() => setScrub(false), 320); }

  const histoOpacity = scrubbing ? 1 : 0.55;

  return (
    <div className={`seek ${scrubbing ? 'scrub' : ''}`}
         onPointerDown={onDown}
         onPointerMove={onMove}
         onPointerUp={onUp}
         onPointerCancel={onUp}>

      <div className="histo" ref={histoRef}>
        <div className="strip"
             style={{
               transform: `translateX(${T}px) scaleX(${Z})`,
               opacity: histoOpacity,
               transition: scrubbing
                 ? 'opacity 180ms ease'
                 : 'transform 320ms cubic-bezier(.2,.7,.2,1), opacity 280ms ease',
             }}>
          <HistoBlocks heights={heights} progress={progress} color={accent} scrubbing={scrubbing} />
        </div>

        <div className={`playhead ${labelEdge === 'left' ? 'left-edge' : ''} ${labelEdge === 'right' ? 'right-edge' : ''}`}
             style={{
               left: phx + 'px',
               transition: scrubbing ? 'none' : 'left 320ms cubic-bezier(.2,.7,.2,1)',
             }}>
          {scrubbing && (
            <div className="pos-label scrub-label"
                 style={{ fontFamily: FONT.meta, color: accent2 }}>
              {fmt(pos)}
            </div>
          )}
        </div>
      </div>

      <div className="time-row" style={{ fontFamily: FONT.meta }}>
        <span>{fmt(pos)}</span>
        <span className="time-remaining">−{fmt(total - pos)}</span>
      </div>
    </div>
  );
}


/* ───────────────────── CONTROLS — single bare row, swappable icon set ───────────────────── */

function Controls({ iconStyle, playing, togglePlay, scrubbing }) {
  const dim = scrubbing ? 0.42 : 1;
  const set = ICON_SETS[iconStyle] || ICON_SETS.thin;

  const SZ = 26;
  const cells = [
    { key: 'back', label: 'Back 30s', icon: <set.back30 style={{ width: SZ, height: SZ }} /> },
    { key: 'prev', label: 'Previous', icon: <set.prev    style={{ width: SZ, height: SZ }} /> },
    { key: 'play', label: 'Play/Pause',
      icon: playing
        ? <set.pause style={{ width: 32, height: 32 }} />
        : <set.play  style={{ width: 32, height: 32 }} />,
      primary: true,
      onClick: togglePlay,
    },
    { key: 'next', label: 'Next',  icon: <set.next style={{ width: SZ, height: SZ }} /> },
    { key: 'more', label: 'More',  icon: <set.more style={{ width: SZ, height: SZ }} /> },
  ];

  return (
    <div className={`controls controls-bare icons-${iconStyle}`} style={{ opacity: dim }}>
      {cells.map(c => (
        <button key={c.key}
                className={`ctrl-cell ${c.primary ? 'ctrl-cell-primary' : ''}`}
                aria-label={c.label}
                onClick={c.onClick}>
          {c.icon}
        </button>
      ))}
    </div>
  );
}


/* ───────────────────── TWEAKS UI ───────────────────── */

function TweaksUI({ t, setTweak }) {
  return (
    <TweaksPanel title="Tweaks · Player for Pryda lovers">
      <TweakSection label="Track" />
      <TweakRadio label="Now playing" value={t.track}
                  options={[
                    { value: 'holo',   label: 'HOLO' },
                    { value: 'pryda',  label: 'Pryda' },
                    { value: 'cirezd', label: 'Cirez D' },
                  ]}
                  onChange={(v) => setTweak('track', v)} />

      <TweakSection label="Palette" />
      <TweakSelect label="Mood" value={t.palette}
                   options={[
                     { value: 'holosphere', label: 'Holosphere — ice + sapphire' },
                     { value: 'mirage',     label: 'Mirage — red + cobalt' },
                     { value: 'aqua',       label: 'Aqua — spray + white' },
                     { value: 'cinder',     label: 'Cinder — amber + ember' },
                     { value: 'mono',       label: 'Mono — pure bone' },
                   ]}
                   onChange={(v) => setTweak('palette', v)} />

      <TweakSection label="Sphere" />
      <TweakSelect label="Render" value={t.sphere}
                   options={[
                     { value: 'pure',    label: 'Pure — clean dots' },
                     { value: 'glow',    label: 'Glow — bloom + additive' },
                     { value: 'scatter', label: 'Scatter — breathing cloud' },
                     { value: 'warp',    label: 'Warp — pinched mesh' },
                   ]}
                   onChange={(v) => setTweak('sphere', v)} />
      <TweakSlider label="Vertical position" value={t.sphereCy}
                   min={0.05} max={0.95} step={0.01}
                   format={(v) => `${Math.round(v * 100)}%`}
                   onChange={(v) => setTweak('sphereCy', v)} />
      <TweakSlider label="Scale" value={t.sphereScale}
                   min={0.35} max={2.2} step={0.01}
                   format={(v) => `${v.toFixed(2)}×`}
                   onChange={(v) => setTweak('sphereScale', v)} />

      <TweakSection label="Controls" />
      <TweakSelect label="Icon style" value={t.iconStyle}
                   options={[
                     { value: 'thin',    label: '01 · Thin — hairline geometry' },
                     { value: 'solid',   label: '02 · Solid — chunky filled' },
                     { value: 'squared', label: '03 · Squared — hardware glyphs' },
                     { value: 'duotone', label: '04 · Duotone — schematic fill' },
                     { value: 'glyph',   label: '05 · Glyph — typographic symbols' },
                   ]}
                   onChange={(v) => setTweak('iconStyle', v)} />
    </TweaksPanel>
  );
}


/* ───────────────────── mount ───────────────────── */

const root = ReactDOM.createRoot(document.getElementById('root'));
root.render(<Player />);
