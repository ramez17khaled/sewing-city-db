/* Sewing City - My space, employees, purchasing, stock & production, bank operations,
   reference lists (loaded after app.js and entry.js) */
"use strict";

Object.assign(SECTION_LABELS, {
  moi: "My space", rh: "Employees (view)", rh_edit: "Employee entry", achats: "Purchasing",
  production_edit: "Production entry", banque_edit: "Bank operations", references: "Reference lists",
});

const today = () => new Date().toISOString().slice(0, 10);
let RH = null;           // HR lookups
let MAT = null;          // raw material lookups
async function hrLookups(force) { return (RH = (!force && RH) || await api("/api/lookups/rh")); }
async function matLookups(force) { return (MAT = (!force && MAT) || await api("/api/lookups/matieres")); }

/** Address fields (city + street + new street), shared by employees and suppliers */
function addressFields(addr, selVil) {
  const cityLabel = (v) => `${v.nom} (${v.province}${v.pays !== "Lebanon" ? ", " + v.pays : ""})`;
  return `
    <label>City<select name="num_vil"><option value="">— not specified —</option>${opts(addr.villes, selVil, cityLabel)}</select></label>
    <label>Street<select name="num_rue"></select></label>
    <label class="full hidden" data-street>New street name<input name="nouvelle_rue" maxlength="50"></label>`;
}
function bindAddress(form, addr, selRue) {
  const wrap = form.querySelector("[data-street]");
  const sync = () => wrap.classList.toggle("hidden", form.num_rue.value !== "new");
  const fill = (selected) => {
    const vil = Number(form.num_vil.value);
    form.num_rue.innerHTML = vil ? `<option value="">— choose —</option>${opts(addr.rues.filter((r) => r.num_vil === vil), selected)}<option value="new">+ New street…</option>` : `<option value="">—</option>`;
    form.num_rue.disabled = !vil;
    sync();
  };
  form.num_vil.addEventListener("change", () => fill());
  form.num_rue.addEventListener("change", sync);
  fill(selRue);
}
function addressPayload(data) {
  if (data.num_rue === "new") { data.num_rue = null; if (!data.nouvelle_rue) throw new Error("Enter the new street name."); }
  else delete data.nouvelle_rue;
  return data;
}

/** Line builder: rows of selects / inputs with a remove button */
function lineBuilder(container, makeRow, onChange) {
  const add = (values) => {
    const div = document.createElement("div");
    div.className = "line";
    div.innerHTML = makeRow(values || {}) + `<button type="button" aria-label="Remove">×</button>`;
    div.querySelector("button").addEventListener("click", () => { div.remove(); onChange?.(); });
    div.querySelectorAll("select, input").forEach((el) => el.addEventListener("input", () => onChange?.()));
    container.appendChild(div);
  };
  return add;
}

// ---------------------------------------------------------------------------
// My space
// ---------------------------------------------------------------------------
loaders.moi = async () => {
  const d = await api("/api/me/space");
  const box = $("#moi-body");
  const account = `
    <div class="card">
      <div class="card-head"><h2>My account</h2><button class="ghost" type="button" id="moi-pwd">Change my password</button></div>
      <dl class="info-list">
        <dt>Login</dt><dd>${esc(d.compte.login)}</dd>
        <dt>Role</dt><dd>${esc(ROLE_NAMES[d.compte.role] || d.compte.role)}</dd>
        <dt>Last login</dt><dd>${d.compte.derniere_connexion ? esc(String(d.compte.derniere_connexion).replace("T", " ").slice(0, 16)) : "—"}</dd>
      </dl>
    </div>`;
  if (!d.employe) {
    box.innerHTML = `<div class="card"><h2>My record</h2><p>Your account is not linked to an employee record yet.
      Ask the administrator to link it (Administration → your account → Linked employee) to see here
      your salary, your transfers and your production.</p></div>${account}`;
    $("#moi-pwd").addEventListener("click", () => $("#btn-password").click());
    return;
  }
  const e = d.employe;
  const thisMonth = today().slice(0, 7);
  const piecesMonth = (d.production_mois.find((r) => r.mois === thisMonth) || {}).pieces || 0;
  const last = d.salaires[0];
  box.innerHTML = `
    <div class="kpis">
      <div class="kpi"><div class="label">Base salary</div><div class="value">${moneyFmt(e.salaire_base, e.devise)}</div><div class="sub">per month</div></div>
      <div class="kpi"><div class="label">Latest transfer</div><div class="value">${last ? moneyFmt(last.montant, last.devise) : "—"}</div><div class="sub">${last ? `salary for ${esc(last.mois)}, on ${fdate(last.date_trans)}` : "no transfer recorded"}</div></div>
      <div class="kpi"><div class="label">Seniority</div><div class="value">${esc(e.anciennete)} year${e.anciennete === 1 ? "" : "s"}</div><div class="sub">since ${fdate(e.date_embauche)}</div></div>
      <div class="kpi"><div class="label">Pieces this month</div><div class="value">${esc(piecesMonth)}</div><div class="sub">recorded production</div></div>
    </div>
    <div class="grid two">
      <div class="card">
        <h2>My record</h2>
        <dl class="info-list">
          <dt>Name</dt><dd>${esc(e.nom_complet)}</dd>
          <dt>Department</dt><dd>${esc(e.nom_dept)}</dd>
          <dt>Specialty</dt><dd>${esc(e.nom_spec)}</dd>
          <dt>Hired</dt><dd>${fdate(e.date_embauche)}</dd>
          <dt>Phone</dt><dd>${esc(e.phone_pers || "—")}</dd>
          <dt>E-mail</dt><dd>${esc(e.email_pers || "—")}</dd>
          <dt>Address</dt><dd>${esc(e.adresse_complete || "—")}</dd>
          <dt>Salary paid to</dt><dd>${e.banque ? `${esc(e.banque)} · ${esc(e.num_compte)}` : "cash"}</dd>
        </dl>
        <p class="hint small" style="margin-top:10px">Something wrong? Ask Accounting to correct your record.</p>
      </div>
      <div class="card">
        <h2>My salaries</h2>
        <div class="table-wrap"><table id="moi-salaires"></table></div>
      </div>
    </div>
    ${d.production.length ? `<div class="grid two">
      <div class="card"><h2>My production per month</h2><div class="chart"><canvas id="chart-moi-prod"></canvas></div></div>
      <div class="card"><h2>My latest pieces</h2><div class="table-wrap"><table id="moi-prod"></table></div></div>
    </div>` : ""}
    ${d.encaissements.length ? `<div class="card"><h2>Payments I collected</h2><div class="table-wrap"><table id="moi-enc"></table></div></div>` : ""}
    ${account}`;
  renderTable($("#moi-salaires"), [
    { label: "Month", key: "mois" },
    { label: "Amount", num: true, fmt: (r) => `<strong>${moneyFmt(r.montant, r.devise)}</strong>` },
    { label: "Transfer on", fmt: (r) => fdate(r.date_trans) },
    { label: "Bank", fmt: (r) => `${esc(r.nom_bq)} · ${esc(r.nom_brh)}` },
  ], d.salaires);
  if (d.production.length) {
    chart("chart-moi-prod", {
      type: "bar",
      data: { labels: d.production_mois.map((r) => r.mois), datasets: [{ data: d.production_mois.map((r) => r.pieces), backgroundColor: PALETTE[0], borderRadius: 6 }] },
      options: { plugins: { legend: { display: false } }, scales: { y: { ticks: { precision: 0 } } } },
    });
    renderTable($("#moi-prod"), [
      { label: "Date", fmt: (r) => fdate(r.date_prod) },
      { label: "Product", fmt: (r) => `${esc(r.nom_prd)}<br><small class="hint">${esc(r.nom_coul)}</small>` },
      { label: "Order", fmt: (r) => (r.num_cmd ? `C-${esc(r.num_cmd)}` : "stock") },
      { label: "Pieces", num: true, key: "qte" },
    ], d.production);
  }
  if (d.encaissements.length) {
    renderTable($("#moi-enc"), [
      { label: "Month", key: "mois" },
      { label: "Paiements", num: true, key: "nb" },
      { label: "Total", num: true, fmt: (r) => moneyFmt(r.total, r.devise) },
    ], d.encaissements);
  }
  $("#moi-pwd").addEventListener("click", () => $("#btn-password").click());
};
const ROLE_NAMES = { ADMIN: "Administrator", DIRECTION: "Management", VENTE: "Sales", COMPTABLE: "Accounting", ACHAT: "Purchasing", PRODUCTION: "Production" };

// ---------------------------------------------------------------------------
// Employees (HR)
// ---------------------------------------------------------------------------
let empRows = [];
loaders.rh = async () => {
  empRows = await api("/api/hr/employees");
  renderEmployees();
};
function renderEmployees() {
  const rows = filterRows(empRows, $("#emp-search").value, ["nom_complet", "nom_dept", "nom_spec", "phone_pers"])
    .filter((e) => $("#emp-inactive").checked || e.actif);
  renderTable($("#table-emps"), [
    { label: "N°", key: "num_emp" },
    { label: "Name", fmt: (e) => `<strong>${esc(e.nom_complet)}</strong>` },
    { label: "Department", key: "nom_dept" },
    { label: "Specialty", key: "nom_spec" },
    { label: "Hired", fmt: (e) => fdate(e.date_embauche) },
    { label: "Salary", num: true, fmt: (e) => moneyFmt(e.salaire_base, e.devise) },
    { label: "Payment", fmt: (e) => (e.banque ? esc(e.banque) : `<span class="badge b-muted">cash</span>`) },
    { label: "Compte web", fmt: (e) => (e.compte_web ? esc(e.compte_web) : `<span class="state-muted">—</span>`) },
    { label: "État", fmt: (e) => (e.actif ? `<span class="badge b-ok">Active</span>` : `<span class="badge b-muted">Left</span>`) },
  ], rows, can("rh_edit") ? openEmployee : null);
}
["#emp-search", "#emp-inactive"].forEach((s) => $(s).addEventListener("input", renderEmployees));
$("#btn-new-emp").addEventListener("click", () => openEmployee(null));

async function openEmployee(e) {
  const [lk, addr] = await Promise.all([hrLookups(), addresses()]);
  openPanel(`
    <h3>${e ? esc(e.nom_complet) : "New employee"}</h3>
    <form class="pay" id="emp-form" autocomplete="off">
      <label>First name<input name="prenom" required maxlength="25" value="${esc(e?.prenom_pers || "")}"></label>
      <label>Last name<input name="nom" required maxlength="25" value="${esc(e?.nom_pers || "")}"></label>
      <label>Father's first name<input name="prenom_pere_emp" required maxlength="25" value="${esc(e?.prenom_pere_emp || "")}"></label>
      <label>Date of birth<input name="datenais_emp" type="date" required value="${esc(e?.datenais_emp || "")}"></label>
      <label>Phone<input name="phone" maxlength="20" inputmode="tel" value="${esc(e?.phone_pers || "")}"></label>
      <label>E-mail<input name="email" type="email" maxlength="50" value="${esc(e?.email_pers || "")}"></label>
      ${addressFields(addr, e?.num_vil)}
      <label>Department<select name="id_dept" required>${opts(lk.departements, e?.id_dept)}</select></label>
      <label>Specialty<select name="num_spec" required>${opts(lk.specialisations, e?.num_spec)}</select></label>
      <label>Hiring date<input name="date_embauche" type="date" required value="${esc(e?.date_embauche || today())}"></label>
      <label>Monthly salary<input name="salaire_base" type="number" step="0.01" min="0.01" required value="${esc(e?.salaire_base ?? "")}"></label>
      <label>Salary currency<select name="devise">${lk.devises.map((x) => `<option ${x.code === (e?.devise || "USD") ? "selected" : ""}>${esc(x.code)}</option>`).join("")}</select></label>
      <label>Payment<select name="id_brh"><option value="">Cash (no account)</option>${opts(lk.branches, e?.id_brh)}</select></label>
      <label class="full" id="acct-wrap">Bank account number<input name="num_compte" maxlength="30" value="${esc(e?.num_compte || "")}"></label>
      ${e ? `<label class="full check"><input type="checkbox" name="actif" ${e.actif ? "checked" : ""}> Active employee (untick when they leave the company: no more salary)</label>` : ""}
      <div class="full" id="emp-msg"></div>
      <div class="full"><button type="submit">${e ? "Save" : "Create the record"}</button></div>
    </form>`);
  const form = $("#emp-form");
  bindAddress(form, addr, e?.num_rue);
  const syncAcct = () => { const cash = !form.id_brh.value; $("#acct-wrap").classList.toggle("hidden", cash); form.num_compte.required = !cash; if (cash) form.num_compte.value = ""; };
  form.id_brh.addEventListener("change", syncAcct); syncAcct();
  form.addEventListener("submit", async (ev) => {
    ev.preventDefault();
    try {
      const data = addressPayload(Object.fromEntries(new FormData(form)));
      if (e) data.actif = form.actif.checked;
      const r = await api(e ? `/api/hr/employees/${e.num_emp}` : "/api/hr/employees", { method: e ? "PATCH" : "POST", body: JSON.stringify(data) });
      if (data.nouvelle_rue) ADDR = null;
      closePanel();
      toast(e ? "Record saved" : `Employee no. ${r.num_emp} created`);
      invalidate("rh", "moi", "admin");
    } catch (err) { showError($("#emp-msg"), err); }
  });
}

// ---------------------------------------------------------------------------
// Purchasing: suppliers and delivery notes
// ---------------------------------------------------------------------------
loaders.achats = async () => {
  const [frs, bl] = await Promise.all([api("/api/suppliers/directory"), api("/api/deliveries")]);
  renderTable($("#table-frs"), [
    { label: "N°", key: "num_frs" },
    { label: "Supplier", fmt: (f) => `<strong>${esc(f.raison_sociale || f.contact)}</strong>` },
    { label: "Contact", key: "contact" },
    { label: "Phone", key: "phone_pers" },
    { label: "Address", key: "adresse_complete", wrap: true },
    { label: "Deliveries", num: true, key: "nb_livraisons" },
    { label: "Amount owed", fmt: (f) => (f.reste_du ? `<strong style="color:var(--warn)">${esc(f.reste_du)}</strong>` : "—") },
  ], frs, can("achat_edit") ? openSupplier : null);
  renderTable($("#table-bl"), [
    { label: "N°", fmt: (b) => `<strong>DN-${esc(b.num_bl)}</strong>` },
    { label: "Date", fmt: (b) => fdate(b.date_bl) },
    { label: "Supplier", key: "raison_sociale" },
    { label: "Lines", num: true, key: "nb_lignes" },
    { label: "Amount", num: true, fmt: (b) => moneyFmt(b.montant, b.devise) },
  ], bl, (b) => openDelivery(b.num_bl));
};
$("#btn-new-frs").addEventListener("click", () => openSupplier(null));
$("#btn-new-bl").addEventListener("click", () => newDelivery());

async function openSupplier(f) {
  const addr = await addresses();
  openPanel(`
    <h3>${f ? esc(f.raison_sociale || f.contact) : "New supplier"}</h3>
    <form class="pay" id="frs-form" autocomplete="off">
      <label class="full">Company name<input name="raison_sociale" required maxlength="60" value="${esc(f?.raison_sociale || "")}"></label>
      <label>Contact first name<input name="prenom" required maxlength="25" value="${esc(f?.prenom_pers || "")}"></label>
      <label>Contact last name<input name="nom" required maxlength="25" value="${esc(f?.nom_pers || "")}"></label>
      <label>Phone<input name="phone" maxlength="20" inputmode="tel" value="${esc(f?.phone_pers || "")}"></label>
      <label>E-mail<input name="email" type="email" maxlength="50" value="${esc(f?.email_pers || "")}"></label>
      ${addressFields(addr, f?.num_vil)}
      <div class="full" id="frs-msg"></div>
      <div class="full"><button type="submit">${f ? "Save" : "Create the supplier"}</button></div>
    </form>`);
  const form = $("#frs-form");
  bindAddress(form, addr, f?.num_rue);
  form.addEventListener("submit", async (ev) => {
    ev.preventDefault();
    try {
      const data = addressPayload(Object.fromEntries(new FormData(form)));
      await api(f ? `/api/suppliers/${f.num_frs}` : "/api/suppliers", { method: f ? "PATCH" : "POST", body: JSON.stringify(data) });
      if (data.nouvelle_rue) ADDR = null;
      closePanel();
      toast(f ? "Supplier saved" : "Supplier created");
      invalidate("achats", "tiers");
    } catch (err) { showError($("#frs-msg"), err); }
  });
}

async function openDelivery(num) {
  const d = await api(`/api/deliveries/${num}`);
  const b = d.livraison;
  const total = d.lignes.reduce((a, l) => a + Number(l.montant), 0);
  openPanel(`
    <h3>Delivery note DN-${esc(b.num_bl)}</h3>
    <div class="meta">${esc(b.raison_sociale)} · ${fdate(b.date_bl)}${b.num_cmd ? ` · for order C-${esc(b.num_cmd)}` : ""}${b.recu_par ? ` · received by ${esc(b.recu_par)}` : ""}</div>
    <div class="table-wrap"><table id="bl-lines"></table></div>
    <div class="total-line"><span>Total</span><span>${moneyFmt(total, b.devise)}</span></div>`);
  renderTable($("#bl-lines"), [
    { label: "Material", fmt: (l) => `${esc(l.nom_mat)}<br><small class="hint">${esc(l.nom_marq)}</small>` },
    { label: "Quantity", num: true, fmt: (l) => `${nf.format(l.qte)} ${esc(l.unite)}` },
    { label: "Unit price", num: true, fmt: (l) => moneyFmt(l.prix_unitaire, b.devise) },
    { label: "Amount", num: true, fmt: (l) => moneyFmt(l.montant, b.devise) },
  ], d.lignes);
}

async function newDelivery() {
  const [frs, mat] = await Promise.all([api("/api/suppliers/list"), matLookups(true)]);
  openPanel(`
    <h3>Receive a delivery</h3>
    <form class="pay" id="bl-form" autocomplete="off">
      <label class="full">Supplier<select name="num_frs" required><option value="">— choose —</option>${opts(frs, "", (f) => f.nom, (f) => f.num_frs)}</select></label>
      <label>Date<input name="date" type="date" required value="${today()}"></label>
      <label>Price currency<select name="devise">${mat.devises.map((x) => `<option>${esc(x.code)}</option>`).join("")}</select></label>
      <label class="full">For order no. (optional)<input name="num_cmd" type="number" min="1" placeholder="ex. 37"></label>
      <div class="full">
        <div class="hint small" style="margin-bottom:6px">Delivered materials: material, quantity, unit price</div>
        <div class="lines" id="bl-lines-form"></div>
        <button type="button" class="link" id="bl-add">+ Add a material</button>
        ${can("achat_edit") ? ` · <button type="button" class="link" id="bl-new-mat">+ New material</button>` : ""}
        <div class="total-line"><span>Total</span><span id="bl-total">0</span></div>
      </div>
      <div class="full" id="bl-msg"></div>
      <div class="full"><button type="submit">Record the delivery</button></div>
    </form>`);
  const form = $("#bl-form");
  const total = () => {
    let sum = 0;
    $$("#bl-lines-form .line").forEach((l) => { sum += (Number(l.querySelector(".l-qte").value) || 0) * (Number(l.querySelector(".l-prix").value) || 0); });
    $("#bl-total").textContent = moneyFmt(sum, form.devise.value);
  };
  const add = lineBuilder($("#bl-lines-form"), () => `
    <select class="l-mat"><option value="">— material —</option>${mat.matieres.map((m) => `<option value="${m.id}">${esc(m.nom)} (${esc(m.unite)})</option>`).join("")}</select>
    <input class="l-qte" type="number" step="any" min="0" placeholder="Quantity" aria-label="Quantity">
    <input class="l-prix" type="number" step="0.01" min="0" placeholder="Unit price" aria-label="Unit price">`, total);
  add();
  $("#bl-add").addEventListener("click", () => add());
  form.devise.addEventListener("change", total);
  $("#bl-new-mat")?.addEventListener("click", () => openMaterial(null, () => newDelivery()));
  form.addEventListener("submit", async (ev) => {
    ev.preventDefault();
    const rows = $$("#bl-lines-form .line").map((l) => ({
      num_mat: Number(l.querySelector(".l-mat").value) || null,
      qte: l.querySelector(".l-qte").value, prix_unitaire: l.querySelector(".l-prix").value,
    })).filter((l) => l.num_mat);
    try {
      const r = await api("/api/deliveries", { method: "POST", body: JSON.stringify({
        num_frs: form.num_frs.value, date: form.date.value, devise: form.devise.value, num_cmd: form.num_cmd.value, rows }) });
      toast(`Delivery DN-${r.num_bl} recorded, stock updated`);
      MAT = null;
      invalidate("achats", "stock", "dashboard");
      openDelivery(r.num_bl);
    } catch (err) { showError($("#bl-msg"), err); }
  });
}

// ---------------------------------------------------------------------------
// Stock & production
// ---------------------------------------------------------------------------
loaders.stock = async () => {
  const [stock, prod] = await Promise.all([api("/api/stock"), api("/api/production")]);
  chart("chart-stock", {
    type: "bar",
    data: {
      labels: stock.map((r) => `${r.nom_mat} (${r.unite})`),
      datasets: [
        { label: "Stock", data: stock.map((r) => r.stock), backgroundColor: stock.map((r) => (r.a_commander ? css("--bad") : PALETTE[1])), borderRadius: 4 },
        { label: "Re-order level", data: stock.map((r) => r.seuil_alerte), backgroundColor: css("--border"), borderRadius: 4 },
      ],
    },
    options: { indexAxis: "y", plugins: { legend: { position: "bottom" } } },
  });
  chart("chart-prod", {
    type: "bar",
    data: { labels: prod.productivite.map((r) => r.employe), datasets: [{ label: "Pieces", data: prod.productivite.map((r) => r.pieces_produites), backgroundColor: PALETTE[0], borderRadius: 6 }] },
    options: { plugins: { legend: { display: false }, tooltip: { callbacks: { afterLabel: (c) => prod.productivite[c.dataIndex].nom_spec } } } },
  });
  renderTable($("#table-stock"), [
    { label: "Material", key: "nom_mat" },
    { label: "Brand", key: "nom_marq" },
    { label: "In", num: true, fmt: (r) => `${nf.format(r.qte_entree)} ${esc(r.unite)}` },
    { label: "Out", num: true, fmt: (r) => `${nf.format(r.qte_sortie)} ${esc(r.unite)}` },
    { label: "Stock", num: true, fmt: (r) => `<strong>${nf.format(r.stock)} ${esc(r.unite)}</strong>` },
    { label: "Level", num: true, fmt: (r) => nf.format(r.seuil_alerte) },
    { label: "État", fmt: (r) => (r.a_commander ? `<span class="badge b-bad">Re-order</span>` : `<span class="badge b-ok">OK</span>`) },
  ], stock, can("achat_edit") ? (r) => openMaterial(r.num_mat) : null);
  renderTable($("#table-productions"), [
    { label: "N°", key: "num_prod" },
    { label: "Date", fmt: (r) => fdate(r.date_prod) },
    { label: "Order", fmt: (r) => (r.num_cmd ? `C-${esc(r.num_cmd)}` : "—") },
    { label: "Product", key: "nom_prd" },
    { label: "Qty", num: true, key: "qte_produite" },
    { label: "Employees", num: true, key: "nb_employes" },
    { label: "Materials used", key: "matieres_utilisees", wrap: true },
  ], prod.productions);
};
$("#btn-new-mat").addEventListener("click", () => openMaterial(null));
$("#btn-new-prod").addEventListener("click", () => openProduction(null));

async function openMaterial(numMat, afterSave) {
  const lk = await matLookups(true);
  const m = numMat ? lk.matieres.find((x) => x.id === numMat) : null;
  openPanel(`
    <h3>${m ? esc(m.nom) : "New raw material"}</h3>
    <form class="pay" id="mat-form" autocomplete="off">
      <label class="full">Name<input name="nom_mat" required maxlength="30" value="${esc(m?.nom || "")}" placeholder="e.g. Linen fabric"></label>
      <label class="full">Description<input name="desc_mat" maxlength="100" value="${esc(m?.desc_mat || "")}" placeholder="e.g. Washed linen, 1.40 m wide"></label>
      <label>Brand<select name="num_marq" required>${opts(lk.marques, m?.num_marq)}</select>
        <button type="button" class="link" data-new="marque">+ New brand</button></label>
      <label>Unit<select name="num_unitm" required>${opts(lk.unites, m?.num_unitm)}</select>
        <button type="button" class="link" data-new="unite_mesure">+ New unit</button></label>
      <div class="subform hidden" id="mat-sub">
        <label>Name<input id="sub-nom" maxlength="70"></label>
        <label id="sub-extra-wrap">Symbole<input id="sub-extra" maxlength="10" placeholder="e.g. m, kg"></label>
        <button type="button" class="ghost" id="sub-save">Create</button>
      </div>
      <label class="full">Re-order level (minimum stock before re-ordering)<input name="seuil_alerte" type="number" step="any" min="0" value="${esc(m?.seuil_alerte ?? 0)}"></label>
      ${m ? `<p class="hint small full">Current stock: <strong>${nf.format(m.stock)} ${esc(m.unite)}</strong>. Stock goes up with deliveries and down with production.</p>` : ""}
      <div class="full" id="mat-msg"></div>
      <div class="full"><button type="submit">${m ? "Save" : "Create the material"}</button></div>
    </form>`);
  const form = $("#mat-form");
  let subType = null;
  $$("[data-new]").forEach((b) => b.addEventListener("click", () => {
    subType = b.dataset.new;
    $("#mat-sub").classList.remove("hidden");
    $("#sub-extra-wrap").classList.toggle("hidden", subType !== "unite_mesure");
    $("#sub-nom").focus();
  }));
  $("#sub-save").addEventListener("click", async () => {
    try {
      const r = await api(`/api/references/${subType}`, { method: "POST", body: JSON.stringify({ nom: $("#sub-nom").value, extra: $("#sub-extra").value }) });
      const fresh = await matLookups(true);
      if (subType === "marque") form.num_marq.innerHTML = opts(fresh.marques, r.id);
      else form.num_unitm.innerHTML = opts(fresh.unites, r.id);
      $("#mat-sub").classList.add("hidden");
      $("#sub-nom").value = ""; $("#sub-extra").value = "";
    } catch (err) { showError($("#mat-msg"), err); }
  });
  form.addEventListener("submit", async (ev) => {
    ev.preventDefault();
    try {
      await api(m ? `/api/materials/${m.id}` : "/api/materials", { method: m ? "PATCH" : "POST", body: JSON.stringify(Object.fromEntries(new FormData(form))) });
      MAT = null;
      toast(m ? "Material saved" : "Material created");
      invalidate("stock");
      if (afterSave) afterSave(); else closePanel();
    } catch (err) { showError($("#mat-msg"), err); }
  });
}

async function openProduction(numCmd) {
  const lk = await api("/api/production/lookups");
  const orders = [...new Map(lk.commandes.map((c) => [c.num_cmd, c])).values()];
  openPanel(`
    <h3>Record a production</h3>
    <form class="pay" id="prod-form" autocomplete="off">
      <label class="full">Order<select name="num_cmd"><option value="">— No order (made for stock) —</option>
        ${orders.map((c) => `<option value="${c.num_cmd}" ${c.num_cmd === numCmd ? "selected" : ""}>C-${c.num_cmd} · ${esc(c.client)}</option>`).join("")}</select></label>
      <label>Product<select name="num_prd" required></select></label>
      <label>Quantity produced<input name="qte" type="number" min="1" value="1" required></label>
      <label class="full">Date<input name="date" type="date" value="${today()}" required></label>
      <div class="full">
        <div class="hint small" style="margin-bottom:6px">Materials used (stock is checked)</div>
        <div class="lines" id="prod-mats"></div>
        <button type="button" class="link" id="prod-add-mat">+ Add a material</button>
      </div>
      <div class="full">
        <div class="hint small" style="margin-bottom:6px">Employees and pieces made by each</div>
        <div class="lines" id="prod-emps"></div>
        <button type="button" class="link" id="prod-add-emp">+ Add an employee</button>
      </div>
      <div class="full" id="prod-msg"></div>
      <div class="full"><button type="submit">Record the production</button></div>
    </form>`);
  const form = $("#prod-form");
  const fillProducts = () => {
    const cmd = Number(form.num_cmd.value);
    const list = cmd ? lk.commandes.filter((c) => c.num_cmd === cmd).map((c) => ({ id: c.num_prd, nom: `${c.nom_prd} (${c.qte} ordered${c.caracteristiques ? " · " + c.caracteristiques : ""})` })) : lk.produits;
    form.num_prd.innerHTML = opts(list);
  };
  form.num_cmd.addEventListener("change", fillProducts);
  fillProducts();
  const addMat = lineBuilder($("#prod-mats"), () => `
    <select class="l-mat"><option value="">— material —</option>${lk.matieres.map((m) => `<option value="${m.id}">${esc(m.nom)} — stock ${nf.format(m.stock)} ${esc(m.unite)}</option>`).join("")}</select>
    <input class="l-qte" type="number" step="any" min="0" placeholder="Quantity" aria-label="Quantity"><span></span>`);
  const addEmp = lineBuilder($("#prod-emps"), () => `
    <select class="l-emp"><option value="">— employee —</option>${lk.employes.map((e) => `<option value="${e.id}">${esc(e.nom)} (${esc(e.nom_spec)})</option>`).join("")}</select>
    <input class="l-qte" type="number" min="1" placeholder="Pieces" aria-label="Pieces"><span></span>`);
  addMat(); addEmp();
  $("#prod-add-mat").addEventListener("click", () => addMat());
  $("#prod-add-emp").addEventListener("click", () => addEmp());
  form.addEventListener("submit", async (ev) => {
    ev.preventDefault();
    const matieres = $$("#prod-mats .line").map((l) => ({ num_mat: Number(l.querySelector(".l-mat").value) || null, qte: l.querySelector(".l-qte").value })).filter((l) => l.num_mat);
    const employes = $$("#prod-emps .line").map((l) => ({ num_emp: Number(l.querySelector(".l-emp").value) || null, qte: l.querySelector(".l-qte").value })).filter((l) => l.num_emp);
    try {
      const r = await api("/api/production", { method: "POST", body: JSON.stringify({
        num_cmd: form.num_cmd.value, num_prd: form.num_prd.value, qte: form.qte.value, date: form.date.value, matieres, employes }) });
      toast(`Production no. ${r.num_prod} recorded`);
      MAT = null;
      invalidate("stock", "commandes", "moi", "dashboard");
      if (form.num_cmd.value && can("commandes")) openOrder(Number(form.num_cmd.value)); else closePanel();
    } catch (err) { showError($("#prod-msg"), err); }
  });
}

// ---------------------------------------------------------------------------
// Bank & payroll, with the operations of Accounting
// ---------------------------------------------------------------------------
let bankLk = null;
loaders.banque = async () => {
  const [d, lk] = await Promise.all([api("/api/bank"), can("banque_edit") ? api("/api/bank/lookups") : null]);
  bankLk = lk;
  if (lk) {
    $("#caisse-summary").textContent = lk.caisse.length
      ? `In the cash register, not deposited yet: ${lk.caisse.map((c) => `${moneyFmt(c.montant, c.devise)} (${c.nb_paiements} payment${c.nb_paiements > 1 ? "s" : ""})`).join(" · ")}`
      : "No customer payment waiting to be deposited.";
  }
  renderTable($("#table-soldes"), [
    { label: "Bank", key: "nom_bq" },
    { label: "In", num: true, fmt: (r) => moneyFmt(r.total_entrees, r.devise) },
    { label: "Out", num: true, fmt: (r) => moneyFmt(r.total_sorties, r.devise) },
    { label: "Balance", num: true, fmt: (r) => `<strong style="color:${r.solde_mouvements < 0 ? "var(--bad)" : "var(--ok)"}">${moneyFmt(r.solde_mouvements, r.devise)}</strong>` },
  ], d.soldes);
  const devises = [...new Set(d.salaires.map((r) => r.devise))].sort().reverse();
  const draw = (dev) => {
    const rows = d.salaires.filter((r) => r.devise === dev);
    chart("chart-salaires", {
      type: "line",
      data: { labels: rows.map((r) => r.mois), datasets: [{ label: dev, data: rows.map((r) => r.total), borderColor: PALETTE[0], backgroundColor: PALETTE[0], tension: 0.3, pointRadius: 5 }] },
      options: { plugins: { legend: { display: false }, tooltip: { callbacks: { label: (c) => `${moneyFmt(c.raw, dev)} · ${rows[c.dataIndex].nb} transfers` } } },
                 scales: { y: { beginAtZero: true, ticks: { callback: (v) => nf.format(v) } } } },
    });
  };
  segmented($("#sal-devise"), devises, devises[0], draw);
  if (devises.length) draw(devises[0]);
  renderTable($("#table-transactions"), [
    { label: "N°", key: "num_trans" },
    { label: "Date", fmt: (r) => fdate(r.date_trans) },
    { label: "Type", fmt: (r) => `<span class="badge ${r.sens === "ENTREE" ? "b-ok" : "b-warn"}">${r.sens === "ENTREE" ? "↓" : "↑"} ${esc(r.desc_type)}</span>` },
    { label: "Amount", num: true, fmt: (r) => moneyFmt(r.valeur_trans, r.devise) },
    { label: "Bank", fmt: (r) => `${esc(r.nom_bq)} · ${esc(r.nom_brh)}` },
    { label: "Beneficiary", fmt: (r) => esc(r.beneficiaire || "") },
    { label: "Linked payments", num: true, key: "nb_paiements_lies" },
    { label: "Reference", key: "reference" },
  ], d.transactions);
};
const bankDone = (text) => { toast(text); invalidate("banque", "dashboard", "factures", "achats", "tiers", "moi"); closePanel(); };

$("#btn-deposit").addEventListener("click", () => {
  const lk = bankLk;
  openPanel(`
    <h3>Deposit the cash at the bank</h3>
    <p>${esc($("#caisse-summary").textContent)}</p>
    <p class="hint">All customer payments collected up to the chosen date and not yet deposited are grouped into one bank transaction per currency. They can no longer be modified.</p>
    <form class="pay" id="dep-form">
      <label>Branch<select name="id_brh" required>${opts(lk.branches)}</select></label>
      <label>Deposit date<input name="date" type="date" value="${today()}" required></label>
      <div class="full" id="dep-msg"></div>
      <div class="full"><button type="submit" ${lk.caisse.length ? "" : "disabled"}>Deposit</button></div>
    </form>`);
  $("#dep-form").addEventListener("submit", async (ev) => {
    ev.preventDefault();
    try {
      const r = await api("/api/bank/deposit", { method: "POST", body: JSON.stringify(Object.fromEntries(new FormData(ev.target))) });
      bankDone(r.transactions ? `${r.transactions} deposit(s) recorded` : "Nothing to deposit at this date");
    } catch (err) { showError($("#dep-msg"), err); }
  });
});

$("#btn-salaries").addEventListener("click", () => {
  const month = today().slice(0, 7);
  openPanel(`
    <h3>Pay salaries</h3>
    <form class="pay" id="sal-form">
      <label>Month paid<input name="mois" type="month" value="${month}" required></label>
      <label>Transfer date<input name="date" type="date" value="${today()}" required></label>
      <div class="full"><div class="table-wrap"><table id="sal-preview"></table></div></div>
      <p class="hint small full">One transfer per active employee with a bank account. An employee can never be paid twice for the same month. Employees paid in cash are not included.</p>
      <div class="full" id="sal-msg"></div>
      <div class="full"><button type="submit" id="sal-submit">Verser</button></div>
    </form>`);
  const form = $("#sal-form");
  const STATE = { A_PAYER: ["To pay", "b-warn"], DEJA_PAYE: ["Already paid", "b-ok"], SANS_COMPTE: ["Cash", "b-muted"], PAS_ENCORE_EMBAUCHE: ["Not hired yet", "b-muted"] };
  const preview = async () => {
    try {
      const p = await api(`/api/bank/salaries/preview?mois=${encodeURIComponent(form.mois.value)}`);
      renderTable($("#sal-preview"), [
        { label: "Employee", key: "nom" },
        { label: "Salary", num: true, fmt: (e) => moneyFmt(e.salaire_base, e.devise) },
        { label: "Bank", fmt: (e) => esc(e.banque || "—") },
        { label: "État", fmt: (e) => `<span class="badge ${STATE[e.etat][1]}">${STATE[e.etat][0]}</span>` },
      ], p.employes);
      const n = p.employes.filter((e) => e.etat === "A_PAYER").length;
      $("#sal-submit").textContent = n ? `Pay ${n} salar${n > 1 ? "ies" : "y"}` : "No salary to pay";
      $("#sal-submit").disabled = !n;
    } catch (err) { showError($("#sal-msg"), err); }
  };
  form.mois.addEventListener("change", preview);
  preview();
  form.addEventListener("submit", async (ev) => {
    ev.preventDefault();
    if (!confirm(`Confirm paying the salaries for ${form.mois.value} ?`)) return;
    try {
      const r = await api("/api/bank/salaries", { method: "POST", body: JSON.stringify(Object.fromEntries(new FormData(form))) });
      bankDone(`${r.virements} salary transfer(s) recorded`);
    } catch (err) { showError($("#sal-msg"), err); }
  });
});

$("#btn-pay-frs").addEventListener("click", () => {
  const lk = bankLk;
  openPanel(`
    <h3>Pay a supplier</h3>
    <form class="pay" id="payf-form">
      <label class="full">Supplier<select name="num_frs" required><option value="">— choose —</option>${opts(lk.fournisseurs, "", (f) => `${f.nom}${f.reste_du ? " · owed " + f.reste_du : ""}`)}</select></label>
      <label>Amount<input name="montant" type="number" step="0.01" min="0.01" required></label>
      <label>Currency<select name="devise">${lk.devises.map((x) => `<option>${esc(x.code)}</option>`).join("")}</select></label>
      <label>Method<select name="mode"><option value="VIREMENT">Transfer</option><option value="CHEQUE">Cheque</option><option value="ESPECES">Cash</option></select></label>
      <label id="payf-brh">From branch<select name="id_brh">${opts(lk.branches)}</select></label>
      <label>Paid by<select name="num_emp">${opts(lk.payeurs, ME.user.num_emp, (p) => `${p.nom} (${p.nom_dept})`)}</select></label>
      <label>Date<input name="date" type="date" value="${today()}" required></label>
      <label class="full">Description<input name="description" maxlength="100" placeholder="e.g. Delivery note DN-6"></label>
      <div class="full" id="payf-msg"></div>
      <div class="full"><button type="submit">Record the payment</button></div>
    </form>`);
  const form = $("#payf-form");
  const sync = () => $("#payf-brh").classList.toggle("hidden", form.mode.value === "ESPECES");
  form.mode.addEventListener("change", sync); sync();
  form.addEventListener("submit", async (ev) => {
    ev.preventDefault();
    try {
      await api("/api/bank/supplier-payment", { method: "POST", body: JSON.stringify(Object.fromEntries(new FormData(form))) });
      bankDone("Supplier payment recorded");
    } catch (err) { showError($("#payf-msg"), err); }
  });
});

// ---------------------------------------------------------------------------
// Administration: reference lists
// ---------------------------------------------------------------------------
let refLists = [];
let refCurrent = "categorie";
const baseAdminLoader = loaders.admin;
loaders.admin = async () => {
  await baseAdminLoader();
  refLists = await api("/api/admin/references");
  renderRefTypes();
  renderRefValues();
};
function renderRefTypes() {
  $("#ref-types").innerHTML = refLists.map((l) => `<button type="button" data-type="${l.type}" class="${l.type === refCurrent ? "on" : ""}"><span>${esc(l.label)}</span><span class="state-muted">${l.values.length}</span></button>`).join("");
  $$("#ref-types button").forEach((b) => b.addEventListener("click", () => { refCurrent = b.dataset.type; renderRefTypes(); renderRefValues(); }));
}
function renderRefValues() {
  const list = refLists.find((l) => l.type === refCurrent);
  const parentList = list.parent ? refLists.find((l) => l.type === list.parent) : null;
  $("#ref-values").innerHTML = `
    ${list.values.map((v) => `
      <div class="ref-row" data-id="${v.id}">
        <input value="${esc(v.nom)}" aria-label="Name">
        ${list.extra ? `<input class="extra" value="${esc(v.extra ?? "")}" aria-label="${esc(list.extra)}" ${list.type === "argent" ? "disabled" : ""}>` : `<span class="parent">${esc(v.parent_nom || "")}</span>`}
        <button type="button" class="ghost" data-act="save" title="Save">✓</button>
        <button type="button" class="ghost" data-act="del" title="Delete">×</button>
      </div>`).join("") || `<p class="hint">No values.</p>`}
    <form class="ref-add" id="ref-add">
      <input name="nom" placeholder="New value" required>
      ${list.extra ? `<input name="extra" placeholder="${esc(list.extra)}">` : "<span></span>"}
      ${parentList ? `<select name="parent" required><option value="">— ${esc(parentList.label.toLowerCase())} —</option>${opts(parentList.values)}</select>` : "<span></span>"}
      <button type="submit">Add</button>
    </form>
    <div id="ref-msg"></div>`;
  const msg = $("#ref-msg");
  const reload = async (text) => { toast(text); refLists = await api("/api/admin/references"); LK = null; RH = null; MAT = null; ADDR = null; renderRefTypes(); renderRefValues(); };
  $$("#ref-values .ref-row").forEach((row) => {
    const id = row.dataset.id;
    row.querySelector("[data-act=save]").addEventListener("click", async () => {
      try {
        await api(`/api/references/${refCurrent}/${id}`, { method: "PATCH", body: JSON.stringify({ nom: row.querySelector("input").value, extra: row.querySelector(".extra")?.value }) });
        reload("Value saved");
      } catch (err) { showError(msg, err); }
    });
    row.querySelector("[data-act=del]").addEventListener("click", async () => {
      if (!confirm(`Delete “${row.querySelector("input").value}”?`)) return;
      try { await api(`/api/references/${refCurrent}/${id}`, { method: "DELETE" }); reload("Value deleted"); }
      catch (err) { showError(msg, err); }
    });
  });
  $("#ref-add").addEventListener("submit", async (ev) => {
    ev.preventDefault();
    try {
      await api(`/api/references/${refCurrent}`, { method: "POST", body: JSON.stringify(Object.fromEntries(new FormData(ev.target))) });
      reload("Value added");
    } catch (err) { showError(msg, err); }
  });
}
