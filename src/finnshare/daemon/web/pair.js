// Browser pairing page: one-time code -> explicit confirmation -> short-lived bridge token.
"use strict";
const $ = (sel) => document.querySelector(sel);
let bridgeToken = "";
let bridgeExpires = 0;

function setText(id, text) { $(id).textContent = text; }
function show(id, visible) { $(id).hidden = !visible; }

function saveSession(token, expires) {
  bridgeToken = token;
  bridgeExpires = Number(expires) || 0;
  try { sessionStorage.setItem("finnshare-bridge", JSON.stringify({ token, expires: bridgeExpires })); } catch (_) {}
}
function clearSession() {
  bridgeToken = "";
  bridgeExpires = 0;
  try { sessionStorage.removeItem("finnshare-bridge"); } catch (_) {}
}
function restoredToken() {
  try {
    const raw = sessionStorage.getItem("finnshare-bridge");
    if (!raw) return "";
    const obj = JSON.parse(raw);
    if (!obj.token || (obj.expires && obj.expires * 1000 < Date.now())) return "";
    bridgeToken = obj.token; bridgeExpires = obj.expires;
    return obj.token;
  } catch (_) { return ""; }
}

async function bridgeFetch(path, opts = {}) {
  opts.headers = { ...(opts.headers || {}), "X-FinnShare-Bridge": bridgeToken };
  const r = await fetch(path, opts);
  const body = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(body.error || `HTTP ${r.status}`);
  return body;
}

async function checkSession() {
  const token = restoredToken();
  if (!token) return false;
  try {
    const s = await bridgeFetch("/api/bridge/session");
    bridgeExpires = s.expires;
    setText("#session-info", `Paired as ${s.browser}. Access expires ${new Date(s.expires * 1000).toLocaleTimeString()}.`);
    setText("#pair-status", "Paired");
    show("#pair-section", false);
    show("#send-section", true);
    await loadDevices(true);
    return true;
  } catch (_) {
    clearSession();
    return false;
  }
}

async function loadDevices(refresh) {
  const select = $("#bridge-target");
  select.replaceChildren();
  setText("#send-status", refresh ? "Searching for devices…" : "");
  try {
    const groups = await bridgeFetch("/api/bridge/devices" + (refresh ? "?refresh=1&timeout=8" : ""));
    for (const g of groups) {
      for (const t of g.targets) {
        const opt = document.createElement("option");
        opt.value = JSON.stringify({ key: t.key });
        opt.textContent = `${g.name} — ${t.protocol}`;
        select.append(opt);
      }
    }
    if (!select.options.length) {
      const opt = document.createElement("option");
      opt.value = ""; opt.textContent = "No devices found";
      select.append(opt);
      setText("#send-status", "No nearby devices found. Make sure the phone/PC is discoverable.");
    } else {
      setText("#send-status", `${select.options.length} target(s) available.`);
    }
  } catch (e) {
    setText("#send-status", `Device search failed: ${e.message}`);
  }
}

async function pairWithCode(code) {
  show("#pair-error", false);
  show("#pair-wait", true);
  $("#pair-button").disabled = true;
  try {
    const r = await fetch("/api/bridge/request", {
      method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ code, browser: navigator.userAgent }),
    });
    const body = await r.json().catch(() => ({}));
    if (!r.ok || !body.allowed) {
      throw new Error(body.error || (body.allowed === false ? "Access was declined." : `HTTP ${r.status}`));
    }
    saveSession(body.token, body.expires);
    if (!(await checkSession())) throw new Error("Session could not be verified.");
  } catch (e) {
    setText("#pair-error", e.message);
    show("#pair-error", true);
  } finally {
    show("#pair-wait", false);
    $("#pair-button").disabled = false;
  }
}

$("#pair-form").addEventListener("submit", (ev) => {
  ev.preventDefault();
  const code = $("#pair-code").value.trim();
  if (code) pairWithCode(code);
});

$("#bridge-refresh").addEventListener("click", () => loadDevices(true));

$("#logout").addEventListener("click", async () => {
  try { await bridgeFetch("/api/bridge/logout", { method: "POST" }); } catch (_) {}
  clearSession();
  setText("#pair-status", "Not paired");
  show("#send-section", false);
  show("#pair-section", true);
});

$("#send-form").addEventListener("submit", async (ev) => {
  ev.preventDefault();
  const target = $("#bridge-target").value;
  const files = $("#bridge-files").files;
  const text = $("#bridge-text").value.trim();
  if (!target || (!files.length && !text)) {
    setText("#send-status", "Choose a device and files or text.");
    return;
  }
  const form = new FormData();
  form.append("target", target);
  if (text) form.append("text", text);
  for (const f of files) form.append("file", f, f.name);
  $("#bridge-send").disabled = true;
  setText("#send-status", "Sending…");
  try {
    const res = await bridgeFetch("/api/bridge/send", { method: "POST", body: form });
    const job = res.job;
    for (let i = 0; i < 1200; i++) {
      await new Promise((r) => setTimeout(r, 500));
      const info = await bridgeFetch(`/api/bridge/job/${encodeURIComponent(job)}`);
      if (info.state === "done") {
        setText("#send-status", "Transfer finished.");
        $("#bridge-files").value = "";
        $("#bridge-text").value = "";
        return;
      }
      if (info.state === "failed" || info.state === "cancelled") {
        throw new Error(info.state === "failed" ? "Transfer failed." : "Transfer cancelled.");
      }
      setText("#send-status", `Sending to ${info.to}…`);
    }
    setText("#send-status", "Transfer is still running; check FinnShare on the computer.");
  } catch (e) {
    setText("#send-status", `Error: ${e.message}`);
  } finally {
    $("#bridge-send").disabled = false;
  }
});

(async () => {
  if (!(await checkSession())) {
    const m = location.hash.match(/code=(\d{6})/);
    if (m) {
      $("#pair-code").value = m[1];
      history.replaceState(null, "", location.pathname);
      pairWithCode(m[1]);
    }
  }
})();
