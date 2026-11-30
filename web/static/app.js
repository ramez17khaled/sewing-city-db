/* Sewing City - web interface (vanilla JS + Chart.js + Mermaid) */
"use strict";

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------
const $ = (sel, root = document) => root.querySelector(sel);
const $$ = (sel, root = document) => [...root.querySelectorAll(sel)];

const esc = (v) => String(v ?? "").replace(/[&<>"']/g, (c) => (
  { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

let ME = null;           // logged-in user, allowed sections, CSRF token
const can = (section) => !!ME && ME.sections.includes(section);

async function api(path, options = {}) {
  const method = (options.method || "GET").toUpperCase();
  const headers = Object.assign({}, options.headers || {});
  if (method !== "GET") {
    headers["X-CSRF-Token"] = ME ? ME.csrf : "";
    if (options.body && !headers["Content-Type"]) headers["Content-Type"] = "application/json";
  }
  const res = await fetch(path, Object.assign({}, options, { method, headers, credentials: "same-origin" }));
  const data = await res.json().catch(() => ({}));
  if (res.status === 401 || data.code === "password_change_required") {
    location.replace("/login");
    throw new Error("Session expired");
  }
  if (!res.ok) throw new Error(data.error || `HTTP ${res.status}`);
  return data;
}

const nf = new Intl.NumberFormat("en-US", { maximumFractionDigits: 2 });
const moneyFmt = (v, cur) => (v == null ? "—" : `${nf.format(v)} ${cur ? (cur === "USD" ? "$" : cur === "LBP" ? "LBP" : cur) : ""}`.trim());
const fdate = (d) => (d ? new Date(d + (d.length === 10 ? "T00:00:00" : "")).toLocaleDateString("en-GB") : "—");

function toast(msg) {
  const t = $("#toast");
  t.textContent = msg;
  t.classList.remove("hidden");
  clearTimeout(toast.timer);
  toast.timer = setTimeout(() => t.classList.add("hidden"), 3000);
}

const STATUS = {
  PAYEE: ["Paid", "b-ok"], PARTIELLE: ["Partly paid", "b-warn"], IMPAYEE: ["Unpaid", "b-bad"],
  EN_ATTENTE: ["Pending", "b-muted"], EN_PRODUCTION: ["In production", "b-info"],
  PRETE: ["Ready", "b-warn"], LIVREE: ["Delivered", "b-ok"], ANNULEE: ["Cancelled", "b-bad"],
};
const PAY_MODES = { ESPECES: "Cash", CHEQUE: "Cheque", VIREMENT: "Transfer", CARTE: "Card" };
const badge = (s) => { const [l, c] = STATUS[s] || [s, "b-muted"]; return `<span class="badge ${c}">${esc(l)}</span>`; };

/** Renders a table. cols: [{key, label, num, fmt(row) -> html, wrap}] */
function renderTable(el, cols, rows, onClick) {
  if (!rows.length) { el.innerHTML = `<tr><td class="empty">No data</td></tr>`; return; }
  el.innerHTML =
    `<thead><tr>${cols.map((c) => `<th class="${c.num ? "num" : ""}">${esc(c.label)}</th>`).join("")}</tr></thead>` +
    `<tbody>${rows.map((r, i) => `<tr data-i="${i}" class="${onClick ? "clickable" : ""}">${cols.map((c) =>
      `<td class="${c.num ? "num" : ""} ${c.wrap ? "wrap" : ""}">${c.fmt ? c.fmt(r) : esc(r[c.key])}</td>`).join("")}</tr>`).join("")}</tbody>`;
  if (onClick) $$("tbody tr", el).forEach((tr) => tr.addEventListener("click", () => onClick(rows[tr.dataset.i])));
}

// ---------------------------------------------------------------------------
// Charts (colors follow the light / dark theme)
// ---------------------------------------------------------------------------
const css = (v) => getComputedStyle(document.documentElement).getPropertyValue(v).trim();
const PALETTE = ["#8a3b5c", "#2f5f9e", "#2f7d4f", "#a8660b", "#6a4c93", "#1b8a8f", "#b3372f", "#5c6b73"];
const charts = {};

function chart(id, config) {
  charts[id]?.destroy();
  Chart.defaults.color = css("--muted");
  Chart.defaults.borderColor = css("--border");
  Chart.defaults.font.family = getComputedStyle(document.body).fontFamily;
  config.options = Object.assign({ responsive: true, maintainAspectRatio: false }, config.options || {});
  charts[id] = new Chart(document.getElementById(id), config);
}

function segmented(el, values, current, onChange) {
  el.innerHTML = values.map((v) => `<button data-v="${esc(v)}" class="${v === current ? "on" : ""}">${esc(v)}</button>`).join("");
  $$("button", el).forEach((b) => b.addEventListener("click", () => {
    $$("button", el).forEach((x) => x.classList.toggle("on", x === b));
    onChange(b.dataset.v);
  }));
}

// ---------------------------------------------------------------------------
// Tabs
// ---------------------------------------------------------------------------
const loaders = {};
const loaded = new Set();

function showTab(name) {
  if (!can(name)) name = ME.sections.includes("dashboard") ? "dashboard" : ME.sections[0];
  $$("#tabs button").forEach((b) => b.classList.toggle("active", b.dataset.tab === name));
  $$(".tab").forEach((s) => s.classList.toggle("active", s.id === `tab-${name}`));
  history.replaceState(null, "", `#${name}`);
  if (!loaded.has(name) && loaders[name]) {
    loaded.add(name);
    loaders[name]().catch((e) => toast(`Error: ${e.message}`));
  }
}
$$("#tabs button").forEach((b) => b.addEventListener("click", () => showTab(b.dataset.tab)));

function reloadAll() { loaded.clear(); const cur = $("#tabs button.active").dataset.tab; showTab(cur); }

// ---------------------------------------------------------------------------
// Dashboard
// ---------------------------------------------------------------------------
loaders.dashboard = async () => {
  const money = can("factures");   // money figures only for roles that see invoices
  const [s, ca, top] = await Promise.all([
    api("/api/summary"), money ? api("/api/turnover") : [], api("/api/top-products"),
  ]);
  $$("[data-money]").forEach((el) => el.classList.toggle("hidden", !money));

  const kpis = [
    { l: "Customers", v: s.clients, sub: `${s.employes} active employees` },
    { l: "Orders in progress", v: s.commandes_en_cours, tab: "commandes" },
  ];
  if (money) {
    const reste = s.reste_a_payer.map((r) => moneyFmt(r.montant, r.devise)).join(" · ") || "0";
    const caisse = s.caisse.map((r) => moneyFmt(r.montant, r.devise)).join(" · ") || "0";
    kpis.push(
      { l: "Open invoices", v: s.factures_ouvertes, sub: `Outstanding: ${reste}`, tab: "factures", alert: s.factures_ouvertes > 0 },
      { l: "Cash not deposited", v: s.caisse.reduce((a, r) => a + r.nb_paiements, 0), sub: caisse, tab: "banque" },
    );
  }
  kpis.push({ l: "Stock alerts", v: s.alertes_stock, sub: "materials below re-order level", tab: "stock", alert: s.alertes_stock > 0 });
  $("#kpis").innerHTML = kpis.map((k) => {
    const clickable = k.tab && can(k.tab);
    return `<div class="kpi ${k.alert ? "alert" : ""} ${clickable ? "clickable" : ""}" data-tab="${clickable ? k.tab : ""}">
      <div class="label">${esc(k.l)}</div><div class="value">${esc(k.v)}</div>
      ${k.sub ? `<div class="sub">${esc(k.sub)}</div>` : ""}</div>`;
  }).join("");
  $$(".kpi.clickable").forEach((k) => k.addEventListener("click", () => showTab(k.dataset.tab)));

  if (money) {
    // Turnover: one currency at a time (USD and LBP have very different scales)
    const devises = [...new Set(ca.map((r) => r.devise))].sort().reverse();
    const drawCA = (dev) => {
      const rows = ca.filter((r) => r.devise === dev);
      chart("chart-ca", {
        type: "bar",
        data: { labels: rows.map((r) => r.mois), datasets: [{ label: `CA (${dev})`, data: rows.map((r) => r.chiffre_affaires), backgroundColor: PALETTE[0], borderRadius: 6 }] },
        options: { plugins: { legend: { display: false }, tooltip: { callbacks: { label: (c) => moneyFmt(c.raw, dev) } } },
                   scales: { y: { ticks: { callback: (v) => nf.format(v) } } } },
      });
    };
    segmented($("#ca-devise"), devises, devises[0], drawCA);
    if (devises.length) drawCA(devises[0]);

    const fact = s.statuts_factures;
    chart("chart-factures", {
      type: "doughnut",
      data: { labels: fact.map((r) => STATUS[r.statut_paiement][0]),
              datasets: [{ data: fact.map((r) => r.n), backgroundColor: fact.map((r) => ({ PAYEE: css("--ok"), PARTIELLE: css("--warn"), IMPAYEE: css("--bad") }[r.statut_paiement])), borderWidth: 0 }] },
      options: { cutout: "62%", plugins: { legend: { position: "right" } } },
    });
  }

  const cmd = s.statuts_commandes;
  chart("chart-commandes", {
    type: "bar",
    data: { labels: cmd.map((r) => STATUS[r.statut][0]), datasets: [{ data: cmd.map((r) => r.n), backgroundColor: PALETTE[1], borderRadius: 6 }] },
    options: { plugins: { legend: { display: false } }, scales: { y: { ticks: { precision: 0 } } } },
  });

  chart("chart-top", {
    type: "bar",
    data: { labels: top.map((r) => r.nom_prd), datasets: [{ data: top.map((r) => r.qte), backgroundColor: PALETTE[2], borderRadius: 6 }] },
    options: { indexAxis: "y", plugins: { legend: { display: false } } },
  });
};

// ---------------------------------------------------------------------------
// Invoices
// ---------------------------------------------------------------------------
let invoiceFilter = "";
loaders.factures = async () => {
  const rows = await api(`/api/invoices${invoiceFilter ? `?statut=${invoiceFilter}` : ""}`);
  renderTable($("#table-factures"), [
    { label: "N°", fmt: (r) => `<strong>F-${esc(r.num_facture)}</strong>` },
    { label: "Date", fmt: (r) => fdate(r.date_facture) },
    { label: "Customer", key: "client" },
    { label: "Total", num: true, fmt: (r) => moneyFmt(r.total, r.devise) },
    { label: "Paid", num: true, fmt: (r) => moneyFmt(r.paye, r.devise) },
    { label: "Balance", num: true, fmt: (r) => `<strong>${moneyFmt(r.reste, r.devise)}</strong>` },
    { label: "Progression", fmt: (r) => `<div class="progress"><span style="width:${r.total ? Math.round((100 * r.paye) / r.total) : 0}%"></span></div>` },
    { label: "Paiements", num: true, key: "nb_paiements" },
    { label: "Status", fmt: (r) => badge(r.statut_paiement) },
  ], rows, (r) => openInvoice(r.num_facture));
};
$$("#facture-filtre button").forEach((b) => b.addEventListener("click", () => {
  $$("#facture-filtre button").forEach((x) => x.classList.toggle("on", x === b));
  invoiceFilter = b.dataset.v;
  loaders.factures();
}));

function openPanel(html) {
  $("#panel-body").innerHTML = html;
  $("#panel").classList.remove("hidden");
  $("#overlay").classList.remove("hidden");
}
function closePanel() { $("#panel").classList.add("hidden"); $("#overlay").classList.add("hidden"); }
$("#panel-close").addEventListener("click", closePanel);
$("#overlay").addEventListener("click", closePanel);
document.addEventListener("keydown", (e) => e.key === "Escape" && closePanel());

let employeesCache, currenciesCache;
async function openInvoice(num) {
  const canPay = can("paiement");
  const [d, emps, curs] = await Promise.all([
    api(`/api/invoices/${num}`),
    canPay ? (employeesCache || api("/api/employees")) : [],
    currenciesCache || api("/api/currencies"),
  ]);
  employeesCache = emps; currenciesCache = curs;
  const f = d.facture;
  const vente = emps.filter((e) => e.actif && ["Sales", "Accounting"].includes(e.nom_dept))
    .sort((a, b) => (a.nom_dept === "Sales" ? 0 : 1) - (b.nom_dept === "Sales" ? 0 : 1));
  const today = new Date().toISOString().slice(0, 10);

  openPanel(`
    <h3>Invoice F-${esc(f.num_facture)} ${badge(f.statut_paiement)}</h3>
    <p><a class="ghost btn-link" href="/factures/${encodeURIComponent(f.num_facture)}/imprimer" target="_blank" rel="noopener">Print / PDF (2 copies)</a></p>
    <div class="meta">${esc(f.client)} · ${fdate(f.date_facture)} · order C-${esc(f.num_cmd)} · seller: ${esc(f.vendeur || "—")}</div>
    <div class="totals">
      <div><small>Total</small><strong>${moneyFmt(f.total, f.devise)}</strong></div>
      <div><small>Paid</small><strong>${moneyFmt(f.paye, f.devise)}</strong></div>
      <div><small>Balance</small><strong>${moneyFmt(f.reste, f.devise)}</strong></div>
    </div>
    <h4>Products</h4>
    <div class="table-wrap"><table id="p-lignes"></table></div>
    <h4>Paiements</h4>
    <div class="table-wrap"><table id="p-paiements"></table></div>
    ${f.reste > 0 && canPay ? `
    <h4>Record a payment</h4>
    <form class="pay" id="pay-form">
      <label>Amount<input name="montant" type="number" step="0.01" min="0.01" required value="${esc(f.reste)}"></label>
      <label>Currency<select name="devise">${curs.map((c) => `<option ${c.code_arg === f.devise ? "selected" : ""}>${esc(c.code_arg)}</option>`).join("")}</select></label>
      <label class="full" id="taux-wrap">Rate: 1 unit paid = ? ${esc(f.devise)}<input name="taux_change" type="number" step="any" min="0" placeholder="e.g. LBP → USD: 0.0000111732 (1/89500)"></label>
      <label>Method<select name="mode"><option value="ESPECES">Cash</option><option value="CHEQUE">Cheque</option><option value="VIREMENT">Transfer</option><option value="CARTE">Card</option></select></label>
      <label>Date<input name="date" type="date" value="${today}" required></label>
      <label class="full">Received by<select name="num_emp">${vente.map((e) => `<option value="${e.num_emp}" ${e.num_emp === ME.user.num_emp ? "selected" : ""}>${esc(e.nom_complet)} (${esc(e.nom_dept)})</option>`).join("")}</select></label>
      <label class="full">Description<input name="description" maxlength="100" placeholder="Instalment…"></label>
      <div class="full" id="pay-msg"></div>
      <div class="full"><button type="submit">Record the payment</button></div>
    </form>
    <p class="hint" style="margin-top:10px">The payment is recorded by <code>sp_enregistrer_paiement</code>: the triggers refuse an amount above the balance, a date before the invoice, etc.</p>` : ""}
  `);

  renderTable($("#p-lignes"), [
    { label: "Product", fmt: (r) => `${esc(r.nom_prd)}<br><small class="hint">${esc(r.nom_mod)} · ${esc(r.nom_coul)}</small>` },
    { label: "Qty", num: true, key: "qte" },
    { label: "P.U.", num: true, fmt: (r) => moneyFmt(r.prix_unitaire, r.devise) },
    { label: "Amount", num: true, fmt: (r) => moneyFmt(r.montant_ligne, r.devise) },
  ], d.lignes);
  renderTable($("#p-paiements"), [
    { label: "Date", fmt: (r) => fdate(r.date_paie) },
    { label: "Amount", num: true, fmt: (r) => moneyFmt(r.montant_paie, r.devise) },
    { label: `En ${f.devise}`, num: true, fmt: (r) => moneyFmt(r.montant_devise_facture, f.devise) },
    { label: "Method", fmt: (r) => esc(PAY_MODES[r.mode_paie] || r.mode_paie) },
    { label: "Bank", fmt: (r) => (r.depose_banque === "OUI" ? `<span class="badge b-ok">Deposited</span>` : `<span class="badge b-muted">Caisse</span>`) },
  ], d.paiements);

  const form = $("#pay-form");
  if (!form) return;
  const syncTaux = () => { $("#taux-wrap").classList.toggle("hidden", form.devise.value === f.devise); };
  form.devise.addEventListener("change", syncTaux);
  syncTaux();
  form.addEventListener("submit", async (e) => {
    e.preventDefault();
    const body = Object.fromEntries(new FormData(form));
    if (body.devise === f.devise) body.taux_change = null;
    try {
      await api(`/api/invoices/${num}/payments`, { method: "POST", body: JSON.stringify(body) });
      toast("Payment recorded");
      loaded.clear(); loaded.add("factures");
      await loaders.factures();
      openInvoice(num);
    } catch (err) {
      $("#pay-msg").innerHTML = `<div class="msg err">Refused by the database: ${esc(err.message)}</div>`;
    }
  });
}

// Orders, catalogue, clients & suppliers: see entry.js

// Stock & production, bank & payroll: see more.js

// ---------------------------------------------------------------------------
// Audit
// ---------------------------------------------------------------------------
const prettyJson = (v) => {
  if (!v) return "";
  try { return esc(JSON.stringify(typeof v === "string" ? JSON.parse(v) : v, null, 1)); } catch { return esc(v); }
};
loaders.audit = async () => {
  const rows = await api("/api/audit");
  renderTable($("#table-audit"), [
    { label: "Date", fmt: (r) => esc(String(r.date_action).replace("T", " ").slice(0, 19)) },
    { label: "Table", key: "nom_table" },
    { label: "Operation", fmt: (r) => `<span class="badge ${{ INSERT: "b-ok", UPDATE: "b-warn", DELETE: "b-bad" }[r.operation]}">${esc(r.operation)}</span>` },
    { label: "Key", key: "cle" },
    { label: "User", key: "utilisateur" },
    { label: "Before", fmt: (r) => `<pre class="json">${prettyJson(r.anciennes)}</pre>` },
    { label: "After", fmt: (r) => `<pre class="json">${prettyJson(r.nouvelles)}</pre>` },
  ], rows);
};

// ---------------------------------------------------------------------------
// Database explorer
// ---------------------------------------------------------------------------
let schema;
const browseState = { name: null, page: 1, col: "", val: "", sort: "", desc: false, exact: false };

loaders.explorer = async () => {
  schema = await api("/api/schema");
  const t = schema.tables.filter((x) => x.type === "BASE TABLE");
  const v = schema.tables.filter((x) => x.type === "VIEW");
  const procs = schema.routines.filter((r) => r.type === "PROCEDURE");
  const funcs = schema.routines.filter((r) => r.type === "FUNCTION");
  $("#obj-stats").textContent = `${t.length} tables · ${v.length} views`;
  $("#schema-overview").innerHTML = `<div class="overview">
      <div><strong>${t.length}</strong><small>tables</small></div>
      <div><strong>${v.length}</strong><small>views</small></div>
      <div><strong>${schema.foreign_keys.length}</strong><small>foreign keys</small></div>
      <div><strong>${schema.triggers.length}</strong><small>triggers</small></div>
      <div><strong>${procs.length}</strong><small>procedures</small></div>
      <div><strong>${funcs.length}</strong><small>functions</small></div>
      <div><strong>${nf.format(t.reduce((a, x) => a + (x.rows || 0), 0))}</strong><small>rows in total</small></div>
    </div>`;
  renderObjectList();
  $("#obj-search").addEventListener("input", renderObjectList);
};

function renderObjectList() {
  const q = $("#obj-search").value.toLowerCase();
  const group = (type, title) => {
    const items = schema.tables.filter((x) => x.type === type && x.name.includes(q));
    if (!items.length) return "";
    return `<div class="obj-group">${title}</div>` + items.map((x) =>
      `<button class="obj ${x.name === browseState.name ? "on" : ""}" data-name="${esc(x.name)}"><span>${esc(x.name)}</span><span class="cnt">${x.rows ?? ""}</span></button>`).join("");
  };
  $("#obj-list").innerHTML = group("BASE TABLE", "Tables") + group("VIEW", "Vues");
  $$("#obj-list .obj").forEach((b) => b.addEventListener("click", () => openObject(b.dataset.name)));
}

const outgoing = (name) => schema.foreign_keys.filter((f) => f.tbl === name);
const incoming = (name) => schema.foreign_keys.filter((f) => f.ref_tbl === name);

function openObject(name, filter) {
  const obj = schema.tables.find((t) => t.name === name);
  Object.assign(browseState, { name, page: 1, col: "", val: "", sort: "", desc: false, exact: false }, filter || {});
  renderObjectList();
  const cols = schema.columns.filter((c) => c.tbl === name);
  const out = outgoing(name);
  const inc = incoming(name);

  $("#obj-info").innerHTML = `<h2>${esc(name)} <span class="badge ${obj.type === "VIEW" ? "b-info" : "b-muted"}">${obj.type === "VIEW" ? "vue" : "table"}</span></h2>
    <p class="hint" style="margin:0">${esc(obj.comment || "")}${obj.rows != null ? ` · ${nf.format(obj.rows)} rows` : ""}</p>
    ${schema.triggers.some((tr) => tr.tbl === name) ? `<p class="hint" style="margin:6px 0 0">Triggers : ${schema.triggers.filter((tr) => tr.tbl === name).map((tr) => `<code>${esc(tr.name)}</code> (${esc(tr.timing)} ${esc(tr.event)})`).join(", ")}</p>` : ""}`;

  // Relations
  const relCard = $("#obj-relations");
  if (obj.type === "BASE TABLE" && (out.length || inc.length)) {
    relCard.classList.remove("hidden");
    const chips = (list, key) => [...new Set(list.map((f) => f[key]))].map((t) => `<button class="chip" data-name="${esc(t)}">${esc(t)}</button>`).join("") || `<span class="hint" style="margin:0">—</span>`;
    $("#relations").innerHTML = `
      <div class="row"><span class="lbl">References (foreign keys) →</span>${chips(out, "ref_tbl")}</div>
      <div class="row"><span class="lbl">← Referenced by</span>${chips(inc, "tbl")}</div>`;
    $$("#relations .chip").forEach((c) => c.addEventListener("click", () => openObject(c.dataset.name)));
    drawMiniER(name, out, inc);
  } else {
    relCard.classList.add("hidden");
  }

  // Structure
  $("#obj-structure").classList.remove("hidden");
  renderTable($("#table-structure"), [
    { label: "Colonne", fmt: (c) => `${c.col_key === "PRI" ? `<span class="key-pk" title="Primary key">PK</span> ` : ""}${esc(c.name)}` },
    { label: "Type", key: "type" },
    { label: "Null", fmt: (c) => (c.nullable === "YES" ? "oui" : "non") },
    { label: "Reference", fmt: (c) => { const f = out.find((x) => x.col === c.name); return f ? `<span class="fk" data-name="${esc(f.ref_tbl)}">${esc(f.ref_tbl)}.${esc(f.ref_col)}</span>` : ""; } },
    { label: "Commentaire", key: "comment", wrap: true },
  ], cols);
  $$("#table-structure .fk").forEach((el) => el.addEventListener("click", () => openObject(el.dataset.name)));

  // Data
  $("#obj-data").classList.remove("hidden");
  $("#filter-col").innerHTML = cols.map((c) => `<option ${c.name === browseState.col ? "selected" : ""}>${esc(c.name)}</option>`).join("");
  $("#filter-val").value = browseState.val;
  loadData();
  $("#obj-info").scrollIntoView({ behavior: "smooth", block: "start" });
}

async function drawMiniER(name, out, inc) {
  const el = $("#er-mini");
  const tables = new Set([name, ...out.map((f) => f.ref_tbl), ...inc.map((f) => f.tbl)]);
  const lines = ["erDiagram"];
  for (const f of out) lines.push(`  ${f.ref_tbl} ||--o{ ${name} : "${f.col}"`);
  for (const f of inc) if (f.tbl !== name) lines.push(`  ${name} ||--o{ ${f.tbl} : "${f.col}"`);
  const c = schema.columns.filter((x) => x.tbl === name);
  lines.push(`  ${name} {`);
  for (const col of c) {
    const key = col.col_key === "PRI" ? " PK" : out.some((f) => f.col === col.name) ? " FK" : "";
    lines.push(`    ${col.type.split("(")[0].replace(/\s.*/, "")} ${col.name}${key}`);
  }
  lines.push("  }");
  try {
    const dark = matchMedia("(prefers-color-scheme: dark)").matches;
    mermaid.initialize({ startOnLoad: false, theme: dark ? "dark" : "neutral", securityLevel: "strict" });
    const { svg } = await mermaid.render(`er-${Date.now()}`, lines.join("\n"));
    el.innerHTML = svg;
    el.title = `${tables.size} related tables`;
  } catch (e) {
    el.innerHTML = `<p class="hint">Diagram unavailable (${esc(e.message)})</p>`;
  }
}

async function loadData() {
  const s = browseState;
  const params = new URLSearchParams({ page: s.page });
  if (s.col && s.val) { params.set("col", s.col); params.set("val", s.val); if (s.exact) params.set("exact", "1"); }
  if (s.sort) { params.set("sort", s.sort); if (s.desc) params.set("desc", "1"); }
  const d = await api(`/api/browse/${encodeURIComponent(s.name)}?${params}`);
  const fkMap = Object.fromEntries(outgoing(s.name).map((f) => [f.col, f]));
  const table = $("#table-data");
  if (!d.rows.length) {
    table.innerHTML = `<tr><td class="empty">No rows</td></tr>`;
  } else {
    table.innerHTML =
      `<thead><tr>${d.columns.map((c) => `<th class="sortable" data-c="${esc(c)}">${esc(c)}${s.sort === c ? (s.desc ? " ▼" : " ▲") : ""}</th>`).join("")}</tr></thead>` +
      `<tbody>${d.rows.map((r) => `<tr>${d.columns.map((c) => {
        const v = r[c];
        if (v === null || v === undefined) return `<td class="null">NULL</td>`;
        const shown = typeof v === "object" ? JSON.stringify(v) : String(v);
        const short = shown.length > 60 ? shown.slice(0, 57) + "…" : shown;
        if (fkMap[c]) return `<td><span class="fk" data-t="${esc(fkMap[c].ref_tbl)}" data-c="${esc(fkMap[c].ref_col)}" data-v="${esc(shown)}" title="Open ${esc(fkMap[c].ref_tbl)}">${esc(short)}</span></td>`;
        return `<td title="${esc(shown)}" class="${typeof v === "number" ? "num" : ""}">${esc(short)}</td>`;
      }).join("")}</tr>`).join("")}</tbody>`;
    $$("th.sortable", table).forEach((th) => th.addEventListener("click", () => {
      s.desc = s.sort === th.dataset.c ? !s.desc : false;
      s.sort = th.dataset.c; s.page = 1; loadData();
    }));
    $$("tbody .fk", table).forEach((el) => el.addEventListener("click", () =>
      openObject(el.dataset.t, { col: el.dataset.c, val: el.dataset.v, exact: true })));
  }
  const pages = Math.max(1, Math.ceil(d.total / d.page_size));
  $("#pager").innerHTML = `<span>${nf.format(d.total)} row(s) · page ${d.page} / ${pages}</span>
    <button id="pg-prev" ${d.page <= 1 ? "disabled" : ""}>‹ Previous</button>
    <button id="pg-next" ${d.page >= pages ? "disabled" : ""}>Next ›</button>`;
  $("#pg-prev").addEventListener("click", () => { s.page--; loadData(); });
  $("#pg-next").addEventListener("click", () => { s.page++; loadData(); });
}

$("#data-filter").addEventListener("submit", (e) => {
  e.preventDefault();
  Object.assign(browseState, { col: $("#filter-col").value, val: $("#filter-val").value.trim(), page: 1, exact: false });
  loadData();
});
$("#filter-reset").addEventListener("click", () => {
  Object.assign(browseState, { col: "", val: "", page: 1, exact: false });
  $("#filter-val").value = "";
  loadData();
});

// Re-draw charts when the OS theme changes
matchMedia("(prefers-color-scheme: dark)").addEventListener("change", reloadAll);

// ---------------------------------------------------------------------------
// Start
// ---------------------------------------------------------------------------
const tabFromHash = () => { const h = location.hash.slice(1); return h in loaders ? h : "dashboard"; };
window.addEventListener("hashchange", () => { closePanel(); showTab(tabFromHash()); });

// ---------------------------------------------------------------------------
// Session: user menu, password change, logout
// ---------------------------------------------------------------------------
function applySession(me) {
  ME = me;
  $("#user-name").textContent = me.user.nom_affiche;
  $("#user-role").textContent = me.user.role_label;
  $("#app-version").textContent = `v${me.version}`;
  if (me.entreprise) { $("#company-name").textContent = me.entreprise; document.title = me.entreprise; }
  $$("#tabs button").forEach((b) => b.classList.toggle("hidden", !can(b.dataset.tab)));
  $$("[data-perm]").forEach((el) => el.classList.toggle("hidden", !can(el.dataset.perm)));
}

$("#btn-logout").addEventListener("click", async () => {
  try { await api("/api/auth/logout", { method: "POST" }); } catch (e) { /* already logged out */ }
  location.replace("/login");
});

$("#btn-password").addEventListener("click", () => {
  openPanel(`
    <h3>Change my password</h3>
    <form class="pay" id="pwd-form" autocomplete="off">
      <label class="full">Current password<input name="current" type="password" autocomplete="current-password" required></label>
      <label class="full">New password<input name="new" type="password" autocomplete="new-password" minlength="10" required></label>
      <label class="full">Confirm<input name="confirm" type="password" autocomplete="new-password" minlength="10" required></label>
      <p class="hint small full">At least 10 characters, with a letter and a digit. Your other sessions will be logged out.</p>
      <div class="full" id="pwd-msg"></div>
      <div class="full"><button type="submit">Save</button></div>
    </form>`);
  $("#pwd-form").addEventListener("submit", async (e) => {
    e.preventDefault();
    const f = e.target;
    if (f.new.value !== f.confirm.value) { $("#pwd-msg").innerHTML = `<div class="msg err">The two passwords are different.</div>`; return; }
    try {
      applySession(await api("/api/auth/password", { method: "POST", body: JSON.stringify({ current: f.current.value, new: f.new.value }) }));
      closePanel();
      toast("Password changed");
    } catch (err) {
      $("#pwd-msg").innerHTML = `<div class="msg err">${esc(err.message)}</div>`;
    }
  });
});

// ---------------------------------------------------------------------------
// Administration (role ADMIN): users, company, security log
// ---------------------------------------------------------------------------
let adminData = { users: [], roles: [], employees: [] };
const LOGIN_EVENTS = { SUCCES: "Login", ECHEC: "Failed login", BLOQUE: "Locked", DECONNEXION: "Logout", MDP_CHANGE: "Password changed",
  COMPTE_CREE: "Account created", COMPTE_MODIFIE: "Account changed", MDP_REINITIALISE: "Password reset" };
const SECTION_LABELS = {
  dashboard: "Dashboard", factures: "Invoices", paiement: "Payment entry", commandes: "Orders",
  tiers: "Customers & suppliers", stock: "Stock & production", banque: "Bank & payroll", audit: "Audit",
  explorer: "DB explorer", admin: "Administration", catalogue: "Catalogue",
  clients_edit: "Customer entry", produits_edit: "Product entry", commandes_edit: "Order entry",
  statut_commande: "Order status", facturer: "Facturation", achat_edit: "Supplier choice",
};

function userStatus(u) {
  if (!u.actif) return `<span class="badge b-muted">Deactivated</span>`;
  if (u.bloque) return `<span class="badge b-bad">Locked</span>`;
  if (u.doit_changer_mdp) return `<span class="badge b-warn">Must change password</span>`;
  return `<span class="badge b-ok">Active</span>`;
}

loaders.admin = async () => {
  const [u, emps, company, logins] = await Promise.all([
    api("/api/admin/users"), api("/api/admin/employees"), api("/api/admin/entreprise"), api("/api/admin/logins"),
  ]);
  adminData = { users: u.users, roles: u.roles, employees: emps };
  const empName = (id) => (emps.find((e) => e.num_emp === id) || {}).nom_complet || "";
  renderTable($("#table-users"), [
    { label: "Login", fmt: (r) => `<strong>${esc(r.login)}</strong>${r.id === ME.user.id ? ` <span class="badge b-info">you</span>` : ""}` },
    { label: "Name", key: "nom_affiche" },
    { label: "Role", key: "role_label" },
    { label: "Linked employee", fmt: (r) => esc(empName(r.num_emp)) },
    { label: "Status", fmt: userStatus },
    { label: "Last login", fmt: (r) => (r.derniere_connexion ? esc(r.derniere_connexion.replace("T", " ").slice(0, 16)) : "never") },
  ], u.users, openUser);
  renderTable($("#table-roles"), [
    { label: "Role", key: "label" },
    { label: "Access", wrap: true, fmt: (r) => r.sections.map((s) => SECTION_LABELS[s] || s).join(", ") },
  ], u.roles);
  const cf = $("#company-form");
  for (const k of ["nom_entreprise", "annee_creation", "phone_1", "phone_2", "email"]) cf[k].value = company[k] ?? "";
  renderTable($("#table-logins"), [
    { label: "Date", fmt: (r) => esc(String(r.date_evenement).replace("T", " ").slice(0, 19)) },
    { label: "Login", key: "login" },
    { label: "Event", fmt: (r) => `<span class="badge ${{ SUCCES: "b-ok", ECHEC: "b-bad", BLOQUE: "b-bad", DECONNEXION: "b-muted" }[r.evenement] || "b-info"}">${esc(LOGIN_EVENTS[r.evenement] || r.evenement)}</span>` },
    { label: "IP address", key: "adresse_ip" },
    { label: "Details", key: "details", wrap: true },
  ], logins);
};

function userForm(u) {
  const order = ["PRODUCTION", "ACHAT", "VENTE", "COMPTABLE", "DIRECTION", "ADMIN"];
  const roles = [...adminData.roles].sort((a, b) => order.indexOf(a.code) - order.indexOf(b.code))
    .map((r) => `<option value="${r.code}" ${u && u.role === r.code ? "selected" : ""}>${esc(r.label)}</option>`).join("");
  const emps = `<option value="">— none —</option>` + adminData.employees
    .filter((e) => !e.compte || (u && e.num_emp === u.num_emp))
    .map((e) => `<option value="${e.num_emp}" ${u && u.num_emp === e.num_emp ? "selected" : ""}>${esc(e.nom_complet)} (${esc(e.nom_dept)})</option>`).join("");
  return `
    <form class="pay" id="user-form" autocomplete="off">
      ${u ? "" : `<label class="full">Login<input name="login" required pattern="[a-z0-9._\\-]{3,50}" placeholder="e.g. r.khoury" autocapitalize="none"></label>`}
      <label class="full">Display name<input name="nom_affiche" required maxlength="80" value="${esc(u ? u.nom_affiche : "")}"></label>
      <label>Role<select name="role">${roles}</select></label>
      <label>E-mail<input name="email" type="email" maxlength="100" value="${esc(u ? u.email || "" : "")}"></label>
      <label class="full">Linked employee<select name="num_emp">${emps}</select></label>
      ${u ? `<label class="full check"><input type="checkbox" name="actif" ${u.actif ? "checked" : ""}> Active account</label>` :
            `<label class="full">Temporary password <small>(leave empty to generate one)</small><input name="password" type="text" minlength="10" maxlength="128" autocomplete="off"></label>`}
      <div class="full" id="user-msg"></div>
      <div class="full actions">
        <button type="submit">${u ? "Save" : "Create the account"}</button>
        ${u ? `<button type="button" class="ghost" id="btn-reset">Reset the password</button>` : ""}
        ${u && u.bloque ? `<button type="button" class="ghost" id="btn-unlock">Unlock</button>` : ""}
      </div>
    </form>`;
}

function showSecret(title, login, pwd) {
  openPanel(`
    <h3>${esc(title)}</h3>
    <p>Give this temporary password to <strong>${esc(login)}</strong>. It will not be shown again.</p>
    <div class="secret">${esc(pwd)}</div>
    <p class="hint">The employee will choose their own password at first sign-in.</p>
    <button class="primary" id="btn-secret-ok" type="button">I have noted the password</button>`);
  $("#btn-secret-ok").addEventListener("click", closePanel);
}

function formPayload(f, creating) {
  const body = { nom_affiche: f.nom_affiche.value.trim(), role: f.role.value, email: f.email.value.trim(),
                 num_emp: f.num_emp.value ? Number(f.num_emp.value) : null };
  if (creating) { body.login = f.login.value.trim().toLowerCase(); if (f.password.value) body.password = f.password.value; }
  else body.actif = f.actif.checked;
  return body;
}

$("#btn-new-user").addEventListener("click", () => {
  openPanel(`<h3>New user</h3>${userForm(null)}`);
  $("#user-form").addEventListener("submit", async (e) => {
    e.preventDefault();
    try {
      const r = await api("/api/admin/users", { method: "POST", body: JSON.stringify(formPayload(e.target, true)) });
      await loaders.admin();
      showSecret("Account created", r.user.login, r.mot_de_passe_temporaire);
    } catch (err) { $("#user-msg").innerHTML = `<div class="msg err">${esc(err.message)}</div>`; }
  });
});

function openUser(u) {
  openPanel(`<h3>${esc(u.login)} ${userStatus(u)}</h3>
    <div class="meta">Created on ${esc(String(u.date_creation).slice(0, 10))}${u.cree_par ? ` by ${esc(u.cree_par)}` : ""}</div>
    ${userForm(u)}`);
  $("#user-form").addEventListener("submit", async (e) => {
    e.preventDefault();
    try {
      await api(`/api/admin/users/${u.id}`, { method: "PATCH", body: JSON.stringify(formPayload(e.target, false)) });
      await loaders.admin();
      closePanel();
      toast("Account updated");
    } catch (err) { $("#user-msg").innerHTML = `<div class="msg err">${esc(err.message)}</div>`; }
  });
  $("#btn-reset").addEventListener("click", async () => {
    if (!confirm(`Generate a new temporary password for ${u.login}? Their open sessions will be closed.`)) return;
    try {
      const r = await api(`/api/admin/users/${u.id}/reset-password`, { method: "POST" });
      await loaders.admin();
      showSecret("Password reset", u.login, r.mot_de_passe_temporaire);
    } catch (err) { $("#user-msg").innerHTML = `<div class="msg err">${esc(err.message)}</div>`; }
  });
  $("#btn-unlock")?.addEventListener("click", async () => {
    try { await api(`/api/admin/users/${u.id}/unlock`, { method: "POST" }); await loaders.admin(); closePanel(); toast("Account unlocked"); }
    catch (err) { $("#user-msg").innerHTML = `<div class="msg err">${esc(err.message)}</div>`; }
  });
}

$("#company-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const body = Object.fromEntries(new FormData(e.target));
  try {
    await api("/api/admin/entreprise", { method: "PUT", body: JSON.stringify(body) });
    $("#company-msg").innerHTML = `<div class="msg ok">Saved</div>`;
    if (body.nom_entreprise) $("#company-name").textContent = body.nom_entreprise;
  } catch (err) { $("#company-msg").innerHTML = `<div class="msg err">${esc(err.message)}</div>`; }
});

// ---------------------------------------------------------------------------
// Start: check the session, then open the requested tab
// ---------------------------------------------------------------------------
api("/api/me")
  .then((me) => {
    applySession(me);
    document.body.classList.remove("booting");
    showTab(tabFromHash());
  })
  .catch(() => location.replace("/login"));
