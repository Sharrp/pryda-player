// player.jsx — Player for Pryda lovers v2 (LED holosphere).

const TWEAK_DEFAULTS = /*EDITMODE-BEGIN*/{
  "iconStyle":  "thin",
  "palette":    "holosphere",
  "track":      "holo",
  "sphereCy":   0.5,
  "sphereScale": 1.0,
  "variant":    "C",
  "bpm":        128,
  "beatsPerRev": 8,
  "beatsPerAxisChange": 8,
  "axisBlendBeats": 1.5,
  "pulseStepDeg": 30,
  "pulseDurMs": 140,
  "ledSubdiv":  4,
  "poleSoftness": 2.4,
  "ledSize":    1.2,
  "meshSubdiv": 1,
  "lineWidthPx": 1.0,
  "vertexDotPx": 2.0
}/*EDITMODE-END*/;

// Approved presets — visible in the side selector. Each one represents a
// concrete look the user wants to keep accessible. New approved options
// can be added here so they're never lost.
const VARIANTS = {
  A: { label: 'A · Pole · Smooth',  style: 'pole',      motion: 'smooth' },
  B: { label: 'B · Pole · Pulse',   style: 'pole',      motion: 'pulse'  },
  C: { label: 'C · Wireframe',      style: 'wireframe', motion: 'pulse'  },
};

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

// Palettes: dotRGB / dotRGB2 / dotRGB3 form a 3-tone scheme — cool side,
// warm side, highlight. Close to monochrome but with hue variation across
// the rotating image, like the reference visuals.
const PALETTES = {
  holosphere: {
    label: "Holosphere",
    accent:  "#dfeeff",
    accent2: "#5a90c8",
    haloRGB: [70, 130, 220],
    dotRGB:  [90, 130, 200],   // cool · sapphire
    dotRGB2: [180, 200, 240],  // warm · ice-blue
    dotRGB3: [245, 250, 255],  // highlight · white
  },
  mirage: {
    label: "Mirage",
    accent:  "#ff5566",
    accent2: "#6080ff",
    haloRGB: [220, 40, 110],
    dotRGB:  [80, 60, 180],    // cool · indigo
    dotRGB2: [220, 60, 110],   // warm · magenta-red
    dotRGB3: [255, 220, 230],  // highlight · pale rose
  },
  aqua: {
    label: "Aqua",
    accent:  "#b9f3e8",
    accent2: "#4ecbb6",
    haloRGB: [60, 200, 200],
    dotRGB:  [50, 130, 150],
    dotRGB2: [130, 220, 200],
    dotRGB3: [240, 255, 250],
  },
  cinder: {
    label: "Cinder",
    accent:  "#ffb350",
    accent2: "#ff5a2e",
    haloRGB: [240, 100, 30],
    dotRGB:  [130, 50, 30],
    dotRGB2: [255, 150, 60],
    dotRGB3: [255, 230, 170],
  },
  mono: {
    label: "Mono",
    accent:  "#f5f1e6",
    accent2: "#a8a59a",
    haloRGB: [180, 180, 180],
    dotRGB:  [90, 90, 95],
    dotRGB2: [180, 180, 180],
    dotRGB3: [255, 255, 255],
  },
};

const FONT = {
  title: '"Space Grotesk", "Inter", system-ui, sans-serif',
  meta:  '"JetBrains Mono", ui-monospace, monospace',
};

const ICON_SETS = {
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
};

const Chevron = (p) => <svg viewBox="0 0 24 24" {...p}><path d="M6 9l6 6 6-6" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round" strokeLinejoin="round"/></svg>;
const QueueIcon = (p) => <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round" {...p}><path d="M4 7h12M4 12h12M4 17h8"/><path d="M19 14l3 3-3 3"/></svg>;

const fmt = (s) => {
  s = Math.max(0, Math.floor(s));
  const m = Math.floor(s / 60), r = s % 60;
  return `${m}:${String(r).padStart(2, '0')}`;
};


function Player({ t, setTweak }) {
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
        <Sphere palette={palette}
                dim={dimSphere} scrubbing={scrubbing}
                cy={t.sphereCy} scale={t.sphereScale}
                style={(VARIANTS[t.variant] || VARIANTS.C).style}
                motion={(VARIANTS[t.variant] || VARIANTS.C).motion}
                bpm={t.bpm}
                beatsPerRev={t.beatsPerRev}
                beatsPerAxisChange={t.beatsPerAxisChange}
                axisBlendBeats={t.axisBlendBeats}
                pulseStepDeg={t.pulseStepDeg}
                pulseDurMs={t.pulseDurMs}
                ledSubdiv={t.ledSubdiv}
                poleSoftness={t.poleSoftness}
                ledSize={t.ledSize}
                meshSubdiv={t.meshSubdiv}
                lineWidthPx={t.lineWidthPx}
                vertexDotPx={t.vertexDotPx} />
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


/* ───────────────────── VARIANT STRIP ───────────────────── */
/* Floats above the phone, lets you flip between approved options. */

function VariantStrip({ value, onChange }) {
  return (
    <div className="variant-strip" style={{ fontFamily: FONT.meta }}>
      {Object.entries(VARIANTS).map(([k, v]) => (
        <button key={k} type="button" className="variant-chip"
                data-on={k === value ? '1' : '0'}
                onClick={() => onChange(k)}>
          {v.label}
        </button>
      ))}
    </div>
  );
}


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
          <HistoDots heights={heights} progress={progress} color={accent} scrubbing={scrubbing} />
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


function TweaksUI({ t, setTweak }) {
  return (
    <TweaksPanel title="Tweaks · Player for Pryda lovers v2">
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

      <TweakSection label="Pole style (LED)" />
      <TweakSlider label="LED subdivision" value={t.ledSubdiv}
                   min={1} max={5} step={1}
                   onChange={(v) => setTweak('ledSubdiv', v)} />
      <TweakSlider label="LED size" value={t.ledSize}
                   min={0.4} max={4} step={0.1}
                   onChange={(v) => setTweak('ledSize', v)} />
      <TweakSlider label="Pole softness" value={t.poleSoftness}
                   min={0.5} max={8} step={0.1}
                   onChange={(v) => setTweak('poleSoftness', v)} />

      <TweakSection label="Wireframe style" />
      <TweakSlider label="Mesh subdivision" value={t.meshSubdiv}
                   min={0} max={3} step={1}
                   onChange={(v) => setTweak('meshSubdiv', v)} />
      <TweakSlider label="Line width (px)" value={t.lineWidthPx}
                   min={0.3} max={3} step={0.1}
                   onChange={(v) => setTweak('lineWidthPx', v)} />
      <TweakSlider label="Vertex dot (px)" value={t.vertexDotPx}
                   min={0} max={6} step={0.2}
                   onChange={(v) => setTweak('vertexDotPx', v)} />

      <TweakSection label="Sphere · Motion" />
      <TweakSlider label="BPM" value={t.bpm}
                   min={60} max={180} step={1}
                   onChange={(v) => setTweak('bpm', v)} />
      <TweakSlider label="Beats / revolution" value={t.beatsPerRev}
                   min={2} max={32} step={1}
                   onChange={(v) => setTweak('beatsPerRev', v)} />
      <TweakSlider label="Beats / axis change" value={t.beatsPerAxisChange}
                   min={1} max={32} step={1}
                   onChange={(v) => setTweak('beatsPerAxisChange', v)} />
      <TweakSlider label="Axis blend (beats)" value={t.axisBlendBeats}
                   min={0.25} max={8} step={0.25}
                   onChange={(v) => setTweak('axisBlendBeats', v)} />
      <TweakSlider label="Pulse step (°)" value={t.pulseStepDeg}
                   min={5} max={180} step={1}
                   onChange={(v) => setTweak('pulseStepDeg', v)} />
      <TweakSlider label="Pulse duration (ms)" value={t.pulseDurMs}
                   min={30} max={400} step={5}
                   onChange={(v) => setTweak('pulseDurMs', v)} />

      <TweakSection label="Sphere · Layout" />
      <TweakSlider label="Vertical position" value={t.sphereCy}
                   min={0.05} max={0.95} step={0.01}
                   onChange={(v) => setTweak('sphereCy', v)} />
      <TweakSlider label="Scale" value={t.sphereScale}
                   min={0.35} max={2.2} step={0.01}
                   onChange={(v) => setTweak('sphereScale', v)} />
    </TweaksPanel>
  );
}


const LS_KEY = 'pryda-v2-variant';

function App() {
  const stored = (() => {
    try { return localStorage.getItem(LS_KEY); } catch (e) { return null; }
  })();
  const initial = stored && VARIANTS[stored]
    ? { ...TWEAK_DEFAULTS, variant: stored }
    : TWEAK_DEFAULTS;
  const [t, setTweak] = useTweaks(initial);
  const changeVariant = (v) => {
    setTweak('variant', v);
    try { localStorage.setItem(LS_KEY, v); } catch (e) { /* ignore */ }
  };
  return (
    <>
      <VariantStrip value={t.variant} onChange={changeVariant} />
      <Player t={t} setTweak={setTweak} />
    </>
  );
}

const root = ReactDOM.createRoot(document.getElementById('root'));
root.render(<App />);
