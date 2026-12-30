const TAB_CONTENT = {
  overview: `
    <div class="pane-grid">
      <div class="glass-box">
        <div style="display:flex;align-items:center;gap:16px">
          <div style="width:82px;height:82px;border-radius:999px;background:conic-gradient(#10b981 0 330deg, rgba(255,255,255,0.08) 330deg);display:grid;place-items:center;flex-shrink:0">
            <div style="width:62px;height:62px;border-radius:999px;background:#0b111d;display:grid;place-items:center;text-align:center">
              <div><strong style="font-size:1.2rem">92</strong><div style="font-size:0.6rem;color:#94a3b8">FOCUS</div></div>
            </div>
          </div>
          <div>
            <div style="font-size:1.05rem;font-weight:700;color:#fbbf24">2.92 W live draw</div>
            <div style="font-size:0.8rem;color:#94a3b8">71% · Health 100.3% · 70 cycles</div>
            <div style="font-size:0.74rem;color:#5F8F6D;margin-top:4px;font-weight:600">✓ Residual published · ledger balanced</div>
          </div>
        </div>
      </div>
      <div class="glass-box">
        <div style="font-size:0.78rem;font-weight:700;margin-bottom:10px;color:#cbd5e1">Top Apps (Real MacBook Sample)</div>
        <div class="bar-row"><div class="bar-top"><span>Antigravity</span><span class="mono">66.1%</span></div><div class="bar-track"><div class="bar-fill" style="width:66%;background:#10b981"></div></div></div>
        <div class="bar-row"><div class="bar-top"><span>Display &amp; System (Base)</span><span class="mono">30.5%</span></div><div class="bar-track"><div class="bar-fill" style="width:31%;background:#f59e0b"></div></div></div>
        <div class="bar-row" style="margin:0"><div class="bar-top"><span>Safari Web Content</span><span class="mono">2.9%</span></div><div class="bar-track"><div class="bar-fill" style="width:6%;background:#06b6d4"></div></div></div>
      </div>
    </div>`,
  battery: `
    <div class="pane-grid">
      <div class="glass-box">
        <div style="font-size:0.78rem;font-weight:700;margin-bottom:10px;color:#fbbf24">Live Power Rails (Zero sudo)</div>
        <div style="display:flex;gap:10px;flex-wrap:wrap;margin-bottom:12px">
          <div style="flex:1;min-width:90px;background:rgba(6,182,212,0.1);padding:10px;border-radius:10px"><div style="font-size:0.68rem;color:#94a3b8">VOLTAGE</div><strong class="mono" style="color:#22d3ee">12.10 V</strong></div>
          <div style="flex:1;min-width:90px;background:rgba(245,158,11,0.1);padding:10px;border-radius:10px"><div style="font-size:0.68rem;color:#94a3b8">CURRENT</div><strong class="mono" style="color:#fbbf24">-246 mA</strong></div>
          <div style="flex:1;min-width:90px;background:rgba(139,92,246,0.12);padding:10px;border-radius:10px"><div style="font-size:0.68rem;color:#94a3b8">GPU RAIL</div><strong class="mono" style="color:#c4b5fd">0.14 W</strong></div>
        </div>
        <div style="font-size:0.76rem;color:#94a3b8">macOS 27.3 restricts non-sudo CPU/ANE IOReport channels; Mac Digital Wellbeing detects this automatically and uses kernel <code>rusage_info_v6</code> nanojoules.</div>
      </div>
      <div class="glass-box">
        <div style="font-size:0.78rem;font-weight:700;margin-bottom:10px;color:#34d399">Honest Split (5 mWh)</div>
        <div class="legend-row"><span><i class="swatch" style="background:#10b981"></i>Attributed Apps</span><strong class="mono">3 mWh</strong></div>
        <div class="legend-row"><span><i class="swatch" style="background:#f59e0b"></i>Display &amp; System</span><strong class="mono">2 mWh</strong></div>
        <div class="legend-row"><span><i class="swatch" style="background:#8b5cf6"></i>Sleep Drain</span><strong class="mono">0 mWh</strong></div>
      </div>
    </div>`,
  focus: `
    <div class="pane-grid">
      <div class="glass-box" style="text-align:center">
        <div style="font-size:0.76rem;color:#c4b5fd;font-weight:700">DEEP FOCUS TIMER</div>
        <div class="mono" style="font-size:2.6rem;font-weight:800;background:linear-gradient(90deg,#a78bfa,#22d3ee);-webkit-background-clip:text;background-clip:text;color:transparent;margin:6px 0">25:00</div>
        <div style="font-size:0.78rem;color:#94a3b8">Pomodoro session with gentle chime &amp; menu bar countdown.</div>
      </div>
      <div class="glass-box">
        <div style="font-size:0.78rem;font-weight:700;margin-bottom:10px;color:#22d3ee">Foreground Timeline Strip</div>
        <div style="display:flex;gap:3px;height:24px;margin-bottom:12px">
          <div style="flex:4;background:#10b981;border-radius:4px"></div>
          <div style="flex:2;background:#06b6d4;border-radius:4px"></div>
          <div style="flex:5;background:#8b5cf6;border-radius:4px"></div>
          <div style="flex:1;background:rgba(255,255,255,0.16);border-radius:4px"></div>
          <div style="flex:3;background:#10b981;border-radius:4px"></div>
        </div>
        <div style="font-size:0.76rem;color:#fb7185">● Sleep Blocker watch: <code>pmset -g assertions</code></div>
      </div>
    </div>`,
  admin: `
    <div class="pane-grid">
      <div class="glass-box">
        <div style="font-size:0.78rem;font-weight:700;margin-bottom:10px;color:#22d3ee">Admin &amp; Diagnostics Controls</div>
        <div class="legend-row"><span>Background Sampling</span><strong class="mono" style="color:#34d399">ACTIVE · 10s</strong></div>
        <div class="legend-row"><span>Blood Engine</span><strong class="mono" style="color:#34d399">wellbeing-engine</strong></div>
        <div class="legend-row"><span>File Permissions</span><strong class="mono" style="color:#34d399">0600 (owner only)</strong></div>
        <div class="legend-row"><span>sudo / FDA / Network</span><strong class="mono" style="color:#34d399">NO / NO / ZERO</strong></div>
      </div>
      <div class="glass-box">
        <div style="font-size:0.78rem;font-weight:700;margin-bottom:10px;color:#cbd5e1">One-Click Actions</div>
        <div style="display:flex;flex-direction:column;gap:8px;font-size:0.82rem">
          <div style="background:rgba(16,185,129,0.18);color:#6ee7b7;padding:8px 12px;border-radius:9px;font-weight:600">✓ Run Blood Self-Test</div>
          <div style="background:rgba(6,182,212,0.14);color:#67e8f9;padding:8px 12px;border-radius:9px;font-weight:600">↓ Export Markdown Report</div>
          <div style="background:rgba(244,63,94,0.14);color:#fda4af;padding:8px 12px;border-radius:9px;font-weight:600">↺ Reset Local Telemetry Log</div>
        </div>
      </div>
    </div>`,
};

const winBody = document.getElementById("winBody");
const tabBtns = Array.from(document.querySelectorAll(".tab-btn"));
function selectTab(name, moveFocus = false) {
  tabBtns.forEach((b) => {
    const active = b.dataset.tab === name;
    b.setAttribute("aria-selected", String(active));
    b.setAttribute("tabindex", active ? "0" : "-1");
    if (active && moveFocus) b.focus();
  });
  winBody.innerHTML = TAB_CONTENT[name] || TAB_CONTENT.overview;
}
tabBtns.forEach((btn, idx) => {
  btn.addEventListener("click", () => selectTab(btn.dataset.tab));
  btn.addEventListener("keydown", (e) => {
    let next = idx;
    if (e.key === "ArrowRight") next = (idx + 1) % tabBtns.length;
    else if (e.key === "ArrowLeft") next = (idx - 1 + tabBtns.length) % tabBtns.length;
    else if (e.key === "Home") next = 0;
    else if (e.key === "End") next = tabBtns.length - 1;
    else return;
    e.preventDefault();
    selectTab(tabBtns[next].dataset.tab, true);
  });
});
selectTab("overview");

// Copy Homebrew pill
const copyBrew = document.getElementById("copyBrew");
const copyTag = document.getElementById("copyTag");
copyBrew?.addEventListener("click", async () => {
  try {
    await navigator.clipboard.writeText("brew install --cask satyamjha108/tap/mac-digital-wellbeing");
    copyTag.textContent = "COPIED";
    setTimeout(() => (copyTag.textContent = "COPY"), 1800);
  } catch {
    copyTag.textContent = "SELECT";
  }
});

// Blood WASM32 live calculator
let wasm = null;
const wasmStatus = document.getElementById("wasmStatus");

async function loadBloodWasm() {
  try {
    const res = await fetch("./wellbeing.wasm");
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const bytes = await res.arrayBuffer();
    const { instance } = await WebAssembly.instantiate(bytes);
    wasm = instance.exports;
    wasmStatus.textContent = "● Running real Blood 0.0.27 WASM (2.0 KB gz)";
  } catch {
    wasm = null;
    wasmStatus.textContent = "● Interactive preview (JS fallback)";
  }
  updateSim();
}

const el = (id) => document.getElementById(id);
function updateSim() {
  const drain = BigInt(el("slDrain").value);
  const w1 = BigInt(el("slW1").value);
  const w2 = BigInt(el("slW2").value);
  const w3 = BigInt(el("slW3").value);
  const basePct = BigInt(el("slBase").value);
  const burners = BigInt(el("slBurn").value);
  const totalW = w1 + w2 + w3;

  el("valDrain").textContent = `${drain} mWh`;
  el("valW1").textContent = `${w1}`;
  el("valW2").textContent = `${w2}`;
  el("valW3").textContent = `${w3}`;
  el("valBase").textContent = `${basePct}%`;
  el("valBurn").textContent = `${burners}`;

  let a1 = 0n, a2 = 0n, a3 = 0n, base = drain, focus = 100n;
  if (wasm) {
    a1 = wasm.mdw_app_share_mwh(drain, w1, totalW, basePct);
    a2 = wasm.mdw_app_share_mwh(drain, w2, totalW, basePct);
    a3 = wasm.mdw_app_share_mwh(drain, w3, totalW, basePct);
    base = wasm.mdw_remainder_mwh(drain, a1, a2, a3);
    focus = wasm.mdw_focus_score(180n, 240n, burners);
  } else if (totalW > 0n) {
    const budget = (drain * (100n - basePct)) / 100n;
    a1 = (budget * w1) / totalW;
    a2 = (budget * w2) / totalW;
    a3 = (budget * w3) / totalW;
    base = drain - (a1 + a2 + a3);
    focus = burners * 10n >= 100n ? 0n : 100n - burners * 10n;
  }

  const pct = (v) => (drain > 0n ? Number((v * 1000n) / drain) / 10 : 0);
  const p1 = pct(a1), p2 = pct(a2), p3 = pct(a3), pb = Math.max(0, 100 - p1 - p2 - p3);

  el("outA1").textContent = `${a1} mWh (${p1.toFixed(1)}%)`;
  el("outA2").textContent = `${a2} mWh (${p2.toFixed(1)}%)`;
  el("outA3").textContent = `${a3} mWh (${p3.toFixed(1)}%)`;
  el("outBase").textContent = `${base} mWh (${pb.toFixed(1)}%)`;
  el("outSum").textContent = `${a1 + a2 + a3 + base} / ${drain} mWh`;
  el("focusVal").textContent = `${focus}`;

  const d1 = p1 * 3.6;
  const d2 = d1 + p2 * 3.6;
  const d3 = d2 + p3 * 3.6;
  el("donut").style.background = `conic-gradient(#5F8F6D 0 ${d1}deg, #2E6FA3 ${d1}deg ${d2}deg, #8577A0 ${d2}deg ${d3}deg, #D4962A ${d3}deg 360deg)`;
}

["slDrain", "slW1", "slW2", "slW3", "slBase", "slBurn"].forEach((id) => {
  el(id)?.addEventListener("input", updateSim);
});
loadBloodWasm();

// IntersectionObserver fallback when scroll-driven animations aren't supported
if (
  !CSS.supports("(animation-timeline: view()) and (animation-range: entry)") &&
  matchMedia("(prefers-reduced-motion: no-preference)").matches
) {
  const obs = new IntersectionObserver(
    (entries) => {
      for (const e of entries) {
        if (e.isIntersecting) {
          e.target.style.transition = "opacity 0.5s ease, transform 0.5s ease";
          e.target.style.opacity = "1";
          e.target.style.transform = "none";
          obs.unobserve(e.target);
        }
      }
    },
    { threshold: 0.12 }
  );
  document.querySelectorAll(".reveal").forEach((node) => {
    node.style.opacity = "0";
    node.style.transform = "translateY(18px)";
    obs.observe(node);
  });
}
