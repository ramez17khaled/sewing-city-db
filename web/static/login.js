/* Sewing City - login page */
"use strict";

let csrf = "";

async function call(path, body) {
  const res = await fetch(path, {
    method: body ? "POST" : "GET",
    headers: body ? { "Content-Type": "application/json", "X-CSRF-Token": csrf } : {},
    body: body ? JSON.stringify(body) : undefined,
    credentials: "same-origin",
  });
  const data = await res.json().catch(() => ({}));
  return { ok: res.ok, status: res.status, data };
}

function message(el, text, kind = "err") {
  el.innerHTML = "";
  if (!text) return;
  const div = document.createElement("div");
  div.className = `msg ${kind}`;
  div.textContent = text;
  el.appendChild(div);
}

function showChange(knownCurrent) {
  document.getElementById("login-form").classList.add("hidden");
  const form = document.getElementById("change-form");
  form.classList.remove("hidden");
  if (knownCurrent) {
    form.current.value = knownCurrent;
    document.getElementById("current-wrap").classList.add("hidden");
  }
  form.new.focus();
}

async function start() {
  const me = await call("/api/me");
  if (me.ok) {
    csrf = me.data.csrf;
    if (!me.data.user.doit_changer_mdp) { location.replace("/"); return; }
    showChange();
    return;
  }
  csrf = (await call("/api/auth/csrf")).data.token || "";
}

document.getElementById("login-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const form = e.target;
  const btn = form.querySelector("button");
  btn.disabled = true;
  const r = await call("/api/auth/login", { login: form.login.value.trim(), password: form.password.value });
  btn.disabled = false;
  if (!r.ok) {
    message(document.getElementById("login-msg"), r.data.error || "Sign-in failed");
    if (r.status === 403) csrf = (await call("/api/auth/csrf")).data.token || "";
    form.password.value = "";
    form.password.focus();
    return;
  }
  csrf = r.data.csrf;
  if (r.data.user.doit_changer_mdp) showChange(form.password.value);
  else location.replace("/");
});

document.getElementById("change-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const form = e.target;
  const msg = document.getElementById("change-msg");
  if (form.new.value !== form.confirm.value) { message(msg, "The two passwords are different."); return; }
  const r = await call("/api/auth/password", { current: form.current.value, new: form.new.value });
  if (!r.ok) {
    message(msg, r.data.error || "Error");
    if (r.data.error && r.data.error.includes("current")) document.getElementById("current-wrap").classList.remove("hidden");
    return;
  }
  location.replace("/");
});

start().catch(() => message(document.getElementById("login-msg"), "Server unavailable. Try again in a moment."));
fetch("/health").then((r) => r.json()).then((h) => { document.getElementById("version").textContent = `v${h.version}`; }).catch(() => {});
