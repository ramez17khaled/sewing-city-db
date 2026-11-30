/* Sewing City - data entry: orders, catalogue, clients (loaded after app.js) */
"use strict";

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------
const STATUS_ORDER = ["EN_ATTENTE", "EN_PRODUCTION", "PRETE", "LIVREE", "ANNULEE"];
const STATUS_ACTION = { EN_ATTENTE: "Back to pending", EN_PRODUCTION: "Start production", PRETE: "Mark as ready", ANNULEE: "Cancel the order" };
let LK = null;          // catalogue lookups (models, groups, categories, colours, currencies)
let ADDR = null;        // cities and streets
let productsCache = null;
let clientsCache = null;

const showError = (el, err) => { el.innerHTML = `<div class="msg err">${esc(err.message || err)}</div>`; };
const opts = (list, selected, label = (x) => x.nom, value = (x) => x.id) =>
  list.map((x) => `<option value="${esc(value(x))}" ${String(value(x)) === String(selected ?? "") ? "selected" : ""}>${esc(label(x))}</option>`).join("");

async function lookups() { return (LK = LK || await api("/api/lookups/catalogue")); }
async function addresses() { return (ADDR = ADDR || await api("/api/lookups/adresses")); }
async function products(force) { return (productsCache = (!force && productsCache) || await api("/api/products")); }
async function clients(force) { return (clientsCache = (!force && clientsCache) || await api("/api/clients/directory")); }

/** After a change: reload the tabs that show this data (the current one now, the others when opened). */
function invalidate(...tabs) {
  tabs.forEach((t) => loaded.delete(t));
  const current = $("#tabs button.active")?.dataset.tab;
  if (tabs.includes(current)) { loaded.add(current); loaders[current]().catch((e) => toast(e.message)); }
}

function filterRows(rows, q, fields) {
  q = q.trim().toLowerCase();
  if (!q) return rows;
  return rows.filter((r) => fields.some((f) => String(r[f] ?? "").toLowerCase().includes(q)));
}

// ---------------------------------------------------------------------------
// Orders
// ---------------------------------------------------------------------------
let ordersRows = [];
loaders.commandes = async () => {
  ordersRows = await api("/api/orders");
  $("#pipeline").innerHTML = STATUS_ORDER.map((s) => `<div class="stage"><div class="n">${ordersRows.filter((r) => r.statut === s).length}</div><div class="l">${badge(s)}</div></div>`).join("");
  renderOrders();
};

function renderOrders() {
  const q = $("#order-search").value.replace(/^c-/i, "");
  renderTable($("#table-commandes"), [
    { label: "N°", fmt: (r) => `<strong>C-${esc(r.num_cmd)}</strong>` },
    { label: "Date", fmt: (r) => fdate(r.date_cmd) },
    { label: "Customer", key: "client" },
    { label: "Products", num: true, key: "nb_produits" },
    { label: "Pieces", num: true, key: "qte_totale" },
    { label: "Catalogue amount", num: true, fmt: (r) => moneyFmt(r.montant_catalogue_usd, "USD") },
    { label: "Status", fmt: (r) => badge(r.statut) },
  ], filterRows(ordersRows, q, ["client", "num_cmd", "statut"]), (r) => openOrder(r.num_cmd));
}
$("#order-search").addEventListener("input", renderOrders);

function productOptions(list, selected) {
  return `<option value="">— product —</option>` + list.filter((p) => p.actif).map((p) =>
    `<option value="${p.num_prd}" data-prix="${p.prix_unitaire}" ${p.num_prd === selected ? "selected" : ""}>${esc(p.nom_prd)} — ${moneyFmt(p.prix_unitaire, "USD")}</option>`).join("");
}

$("#btn-new-order").addEventListener("click", () => newOrder());

async function newOrder(preselectClient) {
  const [cls, prods] = await Promise.all([clients(), products()]);
  const today = new Date().toISOString().slice(0, 10);
  openPanel(`
    <h3>New order</h3>
    <form class="pay" id="order-form" autocomplete="off">
      <label class="full">Customer
        <input type="search" id="client-filter" placeholder="Filter customers…">
        <select name="num_client" required size="5">${opts(cls, preselectClient, (c) => `${c.nom_complet}${c.phone_pers ? " · " + c.phone_pers : ""}${c.nom_vil ? " · " + c.nom_vil : ""}`, (c) => c.num_client)}</select>
        ${can("clients_edit") ? `<button type="button" class="link" id="order-new-client">+ New customer</button>` : ""}
      </label>
      <label>Date<input name="date" type="date" value="${today}" required></label>
      <label>Remark<input name="remarque" maxlength="255" placeholder="e.g. fitting on 10/05"></label>
      <div class="full">
        <div class="hint small" style="margin-bottom:6px">Products (quantity, characteristics chosen by the customer)</div>
        <div class="lines" id="order-lines"></div>
        <button type="button" class="link" id="add-line" style="margin-top:8px">+ Add a product</button>
        <div class="total-line"><span>Catalogue total</span><span id="order-total">0 $</span></div>
      </div>
      <div class="full" id="order-msg"></div>
      <div class="full"><button type="submit">Create the order</button></div>
    </form>`);

  const form = $("#order-form");
  const addLine = () => {
    const div = document.createElement("div");
    div.className = "line";
    div.innerHTML = `<select class="l-prd">${productOptions(prods)}</select>
      <input class="l-qte" type="number" min="1" value="1" aria-label="Quantity">
      <input class="l-car" maxlength="255" placeholder="Size, embroidery…" aria-label="Characteristics">
      <button type="button" aria-label="Remove">×</button>`;
    div.querySelector("button").addEventListener("click", () => { div.remove(); total(); });
    div.querySelectorAll("select, input").forEach((el) => el.addEventListener("input", total));
    $("#order-lines").appendChild(div);
  };
  const total = () => {
    let sum = 0;
    $$("#order-lines .line").forEach((l) => {
      const o = l.querySelector(".l-prd").selectedOptions[0];
      sum += (Number(o?.dataset.prix) || 0) * (Number(l.querySelector(".l-qte").value) || 0);
    });
    $("#order-total").textContent = moneyFmt(sum, "USD");
  };
  addLine();
  $("#add-line").addEventListener("click", addLine);
  $("#client-filter").addEventListener("input", (e) => {
    const q = e.target.value.toLowerCase();
    [...form.num_client.options].forEach((o) => { o.hidden = q && !o.text.toLowerCase().includes(q); });
  });
  $("#order-new-client")?.addEventListener("click", () => openClient(null, (num) => newOrder(num)));

  form.addEventListener("submit", async (e) => {
    e.preventDefault();
    const rows = $$("#order-lines .line").map((l) => ({
      num_prd: Number(l.querySelector(".l-prd").value) || null,
      qte: Number(l.querySelector(".l-qte").value) || 0,
      caracteristiques: l.querySelector(".l-car").value,
    })).filter((l) => l.num_prd);
    if (!form.num_client.value) { showError($("#order-msg"), "Choose a customer."); return; }
    try {
      const r = await api("/api/orders", { method: "POST", body: JSON.stringify({
        num_client: Number(form.num_client.value), date: form.date.value, remarque: form.remarque.value, rows }) });
      toast(`Order C-${r.num_cmd} created`);
      invalidate("commandes", "dashboard", "catalogue");
      openOrder(r.num_cmd);
    } catch (err) { showError($("#order-msg"), err); }
  });
}

async function openOrder(num) {
  const needSuppliers = can("achat_edit");
  const [d, prods, suppliers] = await Promise.all([
    api(`/api/orders/${num}`),
    can("commandes_edit") ? products() : [],
    needSuppliers ? api("/api/suppliers/list") : [],
  ]);
  const c = d.commande;
  const editable = !c.num_facture && !["LIVREE", "ANNULEE"].includes(c.statut);
  const canEditLines = editable && can("commandes_edit");
  const statuses = (ME.statuts || []).filter((s) => s !== c.statut && editable);
  const total = d.lignes.reduce((a, l) => a + Number(l.montant_usd), 0);

  openPanel(`
    <h3>Order C-${esc(c.num_cmd)} ${badge(c.statut)}</h3>
    <div class="meta">${esc(c.client)} · ${fdate(c.date_cmd)}${c.remarque ? ` · ${esc(c.remarque)}` : ""}</div>
    ${c.num_facture ? `<p>Invoiced: ${can("factures") ? `<button class="link" id="open-invoice">invoice F-${esc(c.num_facture)}</button>` : `F-${esc(c.num_facture)}`}</p>` : ""}
    ${editable && can("production_edit") ? `<p><button type="button" class="ghost" id="order-production">Record a production for this order</button></p>` : ""}
    ${statuses.length ? `<div class="status-actions">${statuses.map((s) =>
      `<button type="button" class="${s === "ANNULEE" ? "ghost" : "ghost"}" data-status="${s}">${esc(STATUS_ACTION[s])}</button>`).join("")}</div>` : ""}

    <h4>Ordered products</h4>
    <div class="table-wrap"><table id="o-lignes"></table></div>
    <div class="total-line"><span>Catalogue total</span><span>${moneyFmt(total, "USD")}</span></div>
    ${canEditLines ? `
      <form class="inline-form" id="add-line-form">
        <select name="num_prd" required>${productOptions(prods)}</select>
        <input name="qte" type="number" min="1" value="1" required aria-label="Quantity">
        <input name="caracteristiques" maxlength="255" placeholder="Characteristics">
        <button type="submit" class="ghost">Add</button>
      </form>` : ""}

    ${needSuppliers ? `
      <h4>Raw material supplier</h4>
      <form class="inline-form" id="supplier-form" style="grid-template-columns: 1fr auto">
        <select name="num_frs"><option value="">— none —</option>${opts(suppliers, c.num_frs, (s) => s.nom, (s) => s.num_frs)}</select>
        <button type="submit" class="ghost">Save</button>
      </form>` : (c.fournisseur ? `<p class="hint">Supplier: ${esc(c.fournisseur)}</p>` : "")}

    ${editable && can("facturer") ? `
      <h4>Invoice the order</h4>
      <form class="pay" id="invoice-form">
        <label>Currency<select name="devise">${(LK || (await lookups())).devises.map((x) => `<option>${esc(x.code)}</option>`).join("")}</select></label>
        <label>Date<input name="date" type="date" value="${new Date().toISOString().slice(0, 10)}" required></label>
        <label class="full hidden" id="rate-wrap">Rate: how many <span id="rate-cur"></span> for 1 USD?<input name="taux_usd" type="number" step="any" min="0" placeholder="ex. 89500"></label>
        <p class="hint small full">Catalogue prices (in USD) are converted with this rate. The invoice is issued in 2 copies and the order becomes “Delivered”.</p>
        <div class="full"><button type="submit">Create the invoice</button></div>
      </form>` : ""}
    <div id="order-msg"></div>

    <h4>Production</h4>
    <div class="table-wrap"><table id="o-prod"></table></div>`);

  renderTable($("#o-lignes"), [
    { label: "Product", fmt: (r) => `${esc(r.nom_prd)}<br><small class="hint">${esc(r.nom_coul)}</small>` },
    { label: "Qty", num: true, key: "qte" },
    { label: "Characteristics", key: "caracteristiques", wrap: true },
    { label: "Amount", num: true, fmt: (r) => moneyFmt(r.montant_usd, "USD") },
    ...(canEditLines && d.lignes.length > 1 ? [{ label: "", fmt: (r) => `<button class="rm" data-prd="${r.num_prd}" title="Remove">×</button>` }] : []),
  ], d.lignes);
  renderTable($("#o-prod"), [
    { label: "Date", fmt: (r) => fdate(r.date_prod) },
    { label: "Product", key: "nom_prd" },
    { label: "Qty", num: true, key: "qte_produite" },
    { label: "Materials", key: "matieres_utilisees", wrap: true },
  ], d.production);

  const msg = $("#order-msg");
  const refresh = (text) => { toast(text); invalidate("commandes", "dashboard", "factures"); openOrder(num); };

  $("#open-invoice")?.addEventListener("click", () => openInvoice(c.num_facture));
  $("#order-production")?.addEventListener("click", () => openProduction(num));
  $$("[data-status]").forEach((b) => b.addEventListener("click", async () => {
    if (b.dataset.status === "ANNULEE" && !confirm(`Cancel the order C-${num} ?`)) return;
    try { await api(`/api/orders/${num}/status`, { method: "POST", body: JSON.stringify({ statut: b.dataset.status }) }); refresh("Status changed"); }
    catch (err) { showError(msg, err); }
  }));
  $$("#o-lignes .rm").forEach((b) => b.addEventListener("click", async () => {
    try { await api(`/api/orders/${num}/lines/${b.dataset.prd}`, { method: "DELETE" }); refresh("Product removed"); }
    catch (err) { showError(msg, err); }
  }));
  $("#add-line-form")?.addEventListener("submit", async (e) => {
    e.preventDefault();
    const f = e.target;
    try {
      await api(`/api/orders/${num}/lines`, { method: "POST", body: JSON.stringify({ num_prd: Number(f.num_prd.value), qte: Number(f.qte.value), caracteristiques: f.caracteristiques.value }) });
      refresh("Product added");
    } catch (err) { showError(msg, err); }
  });
  $("#supplier-form")?.addEventListener("submit", async (e) => {
    e.preventDefault();
    try { await api(`/api/orders/${num}/supplier`, { method: "POST", body: JSON.stringify({ num_frs: e.target.num_frs.value || null }) }); refresh("Supplier saved"); }
    catch (err) { showError(msg, err); }
  });
  const inv = $("#invoice-form");
  if (inv) {
    const sync = () => { const usd = inv.devise.value === "USD"; $("#rate-wrap").classList.toggle("hidden", usd); $("#rate-cur").textContent = inv.devise.value; inv.taux_usd.required = !usd; };
    inv.devise.addEventListener("change", sync); sync();
    inv.addEventListener("submit", async (e) => {
      e.preventDefault();
      try {
        const r = await api(`/api/orders/${num}/invoice`, { method: "POST", body: JSON.stringify({ devise: inv.devise.value, date: inv.date.value, taux_usd: inv.taux_usd.value }) });
        toast(`Invoice F-${r.num_facture} created`);
        invalidate("commandes", "dashboard", "factures", "tiers");
        if (can("factures")) openInvoice(r.num_facture); else openOrder(num);
      } catch (err) { showError(msg, err); }
    });
  }
}

// ---------------------------------------------------------------------------
// Catalogue
// ---------------------------------------------------------------------------
loaders.catalogue = async () => {
  const [lk] = await Promise.all([lookups(), products(true)]);
  const sel = $("#product-category");
  if (sel.options.length === 1) sel.insertAdjacentHTML("beforeend", opts(lk.categories, "", (x) => x.nom, (x) => x.nom));
  renderProducts();
};

function renderProducts() {
  const cat = $("#product-category").value;
  const showInactive = $("#product-inactive").checked;
  const rows = filterRows(productsCache || [], $("#product-search").value, ["nom_prd", "nom_mod", "nom_coul", "nom_catg"])
    .filter((p) => (showInactive || p.actif) && (!cat || p.nom_catg === cat));
  renderTable($("#table-products"), [
    { label: "N°", key: "num_prd" },
    { label: "Product", fmt: (p) => `<strong>${esc(p.nom_prd)}</strong>` },
    { label: "Model", key: "nom_mod" },
    { label: "Category", key: "nom_catg" },
    { label: "Âge", key: "nom_grp" },
    { label: "Colour", key: "nom_coul" },
    { label: "Price", num: true, fmt: (p) => moneyFmt(p.prix_unitaire, "USD") },
    { label: "Ordered", num: true, key: "qte_commandee" },
    { label: "État", fmt: (p) => (p.actif ? `<span class="badge b-ok">Active</span>` : `<span class="badge b-muted">Inactive</span>`) },
  ], rows, can("produits_edit") ? openProduct : null);
}
["#product-search", "#product-category", "#product-inactive"].forEach((s) => $(s).addEventListener("input", renderProducts));
$("#btn-new-product").addEventListener("click", () => openProduct(null));

async function openProduct(p) {
  const lk = await lookups();
  openPanel(`
    <h3>${p ? `Product no. ${esc(p.num_prd)}` : "New product"}</h3>
    <form class="pay" id="product-form" autocomplete="off">
      <label class="full">Name<input name="nom_prd" required maxlength="40" value="${esc(p?.nom_prd || "")}"></label>
      <label class="full">Model
        <select name="num_mod" required>${opts(lk.modeles, p?.num_mod)}</select>
        <button type="button" class="link" id="new-model">+ New model</button>
      </label>
      <div class="subform hidden" id="model-form">
        <label>Model name<input id="model-name" maxlength="30"></label>
        <label>Remark<input id="model-note" maxlength="100"></label>
        <button type="button" class="ghost" id="save-model">Create</button>
      </div>
      <label>Category<select name="num_catg" required>${opts(lk.categories, p?.num_catg)}</select></label>
      <label>Age group<select name="num_grp" required>${opts(lk.groupes, p?.num_grp)}</select></label>
      <label>Colour<select name="num_coul" required>${opts(lk.couleurs, p?.num_coul)}</select></label>
      <label>Price (USD)<input name="prix_unitaire" type="number" step="0.01" min="0" required value="${esc(p?.prix_unitaire ?? "")}"></label>
      ${p ? `<label class="full check"><input type="checkbox" name="actif" ${p.actif ? "checked" : ""}> Active product (can be ordered)</label>
             <p class="hint small full">Changing the price does not change invoices already issued.</p>` : ""}
      <div class="full" id="product-msg"></div>
      <div class="full"><button type="submit">${p ? "Save" : "Create the product"}</button></div>
    </form>`);
  const form = $("#product-form");
  $("#new-model").addEventListener("click", () => $("#model-form").classList.toggle("hidden"));
  $("#save-model").addEventListener("click", async () => {
    try {
      const r = await api("/api/models", { method: "POST", body: JSON.stringify({ nom: $("#model-name").value, remarque: $("#model-note").value }) });
      LK = null;
      const fresh = await lookups();
      form.num_mod.innerHTML = opts(fresh.modeles, r.id);
      $("#model-form").classList.add("hidden");
    } catch (err) { showError($("#product-msg"), err); }
  });
  form.addEventListener("submit", async (e) => {
    e.preventDefault();
    const data = Object.fromEntries(new FormData(form));
    if (p) data.actif = form.actif.checked;
    try {
      await api(p ? `/api/products/${p.num_prd}` : "/api/products", { method: p ? "PATCH" : "POST", body: JSON.stringify(data) });
      closePanel();
      toast(p ? "Product saved" : "Product created");
      productsCache = null;
      invalidate("catalogue");
    } catch (err) { showError($("#product-msg"), err); }
  });
}

// ---------------------------------------------------------------------------
// Clients & suppliers
// ---------------------------------------------------------------------------
loaders.tiers = async () => {
  const [, c, f] = await Promise.all([clients(true), api("/api/clients"), api("/api/suppliers")]);
  renderDirectory();
  renderTable($("#table-clients"), [
    { label: "Customer", key: "client" },
    { label: "Invoices", num: true, key: "nb_factures" },
    { label: "Total", num: true, fmt: (r) => moneyFmt(r.total_facture, r.devise) },
    { label: "Balance due", num: true, fmt: (r) => (r.reste_a_payer > 0 ? `<strong style="color:var(--bad)">${moneyFmt(r.reste_a_payer, r.devise)}</strong>` : moneyFmt(0, r.devise)) },
  ], c);
  renderTable($("#table-fournisseurs"), [
    { label: "Supplier", key: "raison_sociale" },
    { label: "Purchasing", num: true, fmt: (r) => moneyFmt(r.total_achats, r.devise) },
    { label: "Paid", num: true, fmt: (r) => moneyFmt(r.total_paye, r.devise) },
    { label: "Amount owed", num: true, fmt: (r) => (r.reste_du > 0 ? `<strong style="color:var(--warn)">${moneyFmt(r.reste_du, r.devise)}</strong>` : moneyFmt(0, r.devise)) },
  ], f);
};

function renderDirectory() {
  renderTable($("#table-directory"), [
    { label: "N°", key: "num_client" },
    { label: "Name", fmt: (c) => `<strong>${esc(c.nom_complet)}</strong>` },
    { label: "Phone", key: "phone_pers" },
    { label: "E-mail", key: "email_pers" },
    { label: "Address", key: "adresse_complete", wrap: true },
    { label: "Orders", num: true, key: "nb_commandes" },
  ], filterRows(clientsCache || [], $("#client-search").value, ["nom_complet", "phone_pers", "email_pers", "adresse_complete"]),
  can("clients_edit") ? (c) => openClient(c) : null);
}
$("#client-search").addEventListener("input", renderDirectory);
$("#btn-new-client").addEventListener("click", () => openClient(null));

async function openClient(c, afterCreate) {
  const addr = await addresses();
  const cityLabel = (v) => `${v.nom} (${v.province}${v.pays !== "Lebanon" ? ", " + v.pays : ""})`;
  openPanel(`
    <h3>${c ? esc(c.nom_complet) : "New customer"}</h3>
    <form class="pay" id="client-form" autocomplete="off">
      <label>First name<input name="prenom" required maxlength="25" value="${esc(c?.prenom_pers || "")}"></label>
      <label>Last name<input name="nom" required maxlength="25" value="${esc(c?.nom_pers || "")}"></label>
      <label>Phone<input name="phone" maxlength="20" inputmode="tel" value="${esc(c?.phone_pers || "")}" placeholder="ex. 71 123 456"></label>
      <label>E-mail<input name="email" type="email" maxlength="50" value="${esc(c?.email_pers || "")}"></label>
      <label>City<select name="num_vil"><option value="">— not specified —</option>${opts(addr.villes, c?.num_vil, cityLabel)}</select></label>
      <label>Street<select name="num_rue"></select></label>
      <label class="full hidden" id="street-wrap">New street name<input name="nouvelle_rue" maxlength="50"></label>
      <div class="full" id="client-msg"></div>
      <div class="full"><button type="submit">${c ? "Save" : "Create the customer"}</button></div>
    </form>`);
  const form = $("#client-form");
  const fillStreets = (selected) => {
    const vil = Number(form.num_vil.value);
    const streets = addr.rues.filter((r) => r.num_vil === vil);
    form.num_rue.innerHTML = vil ? `<option value="">— choose —</option>${opts(streets, selected)}<option value="new">+ New street…</option>` : `<option value="">—</option>`;
    form.num_rue.disabled = !vil;
    syncStreet();
  };
  const syncStreet = () => { $("#street-wrap").classList.toggle("hidden", form.num_rue.value !== "new"); };
  form.num_vil.addEventListener("change", () => fillStreets());
  form.num_rue.addEventListener("change", syncStreet);
  fillStreets(c?.num_rue);

  form.addEventListener("submit", async (e) => {
    e.preventDefault();
    const data = Object.fromEntries(new FormData(form));
    if (data.num_rue === "new") { data.num_rue = null; if (!data.nouvelle_rue) { showError($("#client-msg"), "Enter the new street name."); return; } }
    else delete data.nouvelle_rue;
    try {
      const r = await api(c ? `/api/clients/${c.num_client}` : "/api/clients", { method: c ? "PATCH" : "POST", body: JSON.stringify(data) });
      if (data.nouvelle_rue) ADDR = null;
      clientsCache = null;
      toast(c ? "Customer saved" : "Customer created");
      invalidate("tiers");
      if (afterCreate && r.num_client) afterCreate(r.num_client); else closePanel();
    } catch (err) { showError($("#client-msg"), err); }
  });
}
