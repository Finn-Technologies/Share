// Handshake web build (GitHub Pages). The same screens as daemon/web/app.js,
// on AnEntrypoint/wireweave instead of the local daemon. Peer-supplied strings
// (device and file names, texts) are always inserted as text, never as HTML.
import { createWire, newPairCode, loadZone, canReceiveToFolder } from "./wire.js";
import qrcode from "./vendor/qrcode-generator.js";

const $ = (sel) => document.querySelector(sel);
const LS_ALIAS = "finnshare-alias";
const DEVICE_ICONS = {
  desktop: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8.5 20h7M12 16v4"/></svg>',
  phone: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="7" y="2.5" width="10" height="19" rx="2.5"/><path d="M11 18.2h2"/></svg>',
  tablet: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="4" y="2.5" width="16" height="19" rx="2.5"/><path d="M11 18.2h2"/></svg>',
};
const FILE_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 3.5h7l5 5v12H6v-17Z"/><path d="M13 3.5v5h5"/></svg>';
const iconFor = (kind) => DEVICE_ICONS[kind] || DEVICE_ICONS.desktop;
const localKind = () => (wire && typeof wire.kind === "function" ? wire.kind() : "desktop");
let toastTimer = null;
let dragTimer = null;
let dropViewCount = -1;
let pendingQueue = [];
let pendingSheetFiles = [];
let pendingSheetEntries = [];
const jobs = new Map();        // job id -> {info, files: Map(name -> {done,size}), state, error}
const unchecked = new Map();   // offer id -> Set of file ids the user unticked
let offers = [];               // incoming offers, oldest first
let pendingPair = null;        // {name} while a joiner waits for approval (host side)
let devices = [];              // paired devices, online or not
let nearbyList = [];           // unpaired devices on this network, online
let deviceByPk = new Map();    // online devices by key, for the text sender
let wire = null;
let alias = "";
let folder = null;             // the receive folder handle, once chosen
let folderReady = false;       // true while the browser grants write access to it

// -- receive folder: chosen once, kept in IndexedDB ------------------------

const openDb = () => new Promise((res, rej) => {
  const req = indexedDB.open("finnshare", 1);
  req.onupgradeneeded = () => req.result.createObjectStore("kv");
  req.onsuccess = () => res(req.result);
  req.onerror = () => rej(req.error);
});

async function kv(mode, run) {
  const db = await openDb();
  return new Promise((res, rej) => {
    const tx = db.transaction("kv", mode);
    const req = run(tx.objectStore("kv"));
    tx.oncomplete = () => res(req.result);
    tx.onerror = () => rej(tx.error);
  });
}

// A test double or a browser without storable handles stays in memory only.
async function saveFolder(handle) {
  try { await kv("readwrite", (s) => s.put(handle, "receive")); } catch { /* memory only */ }
}

async function loadFolder() {
  try { return await kv("readonly", (s) => s.get("receive")) || null; } catch { return null; }
}

async function refreshFolder() {
  folder = folder || (await loadFolder());
  folderReady = Boolean(folder) && (await folder.queryPermission({ mode: "readwrite" })) === "granted";
  renderFolder();
}

// Picking happens inside the click, so the picker opens synchronously.
async function chooseFolder() {
  let handle;
  try {
    handle = await window.showDirectoryPicker({ mode: "readwrite", id: "finnshare-receive" });
  } catch {
    return;                                              // cancelled
  }
  folder = handle;
  folderReady = true;
  await saveFolder(handle);
  renderFolder();
  addLog(`Accepted files will be written into “${handle.name}”`);
}

async function allowFolder() {
  if (!folder) return;
  folderReady = (await folder.requestPermission({ mode: "readwrite" })) === "granted";
  renderFolder();
}

async function forgetFolder() {
  folder = null;
  folderReady = false;
  try { await kv("readwrite", (s) => s.delete("receive")); } catch { /* nothing stored */ }
  renderFolder();
}

function renderFolder() {
  const supported = canReceiveToFolder();
  $("#folder-note").hidden = supported;
  $("#folder-choose").disabled = !supported;
  $("#folder-state").textContent = !folder ? "Not set"
    : folderReady ? `Writing to “${folder.name}”`
    : `“${folder.name}” needs permission again`;
  $("#folder-allow").hidden = !(folder && !folderReady);
  $("#folder-forget").hidden = !folder;
}

// Paired devices write straight into the chosen folder; everyone else still asks.
const isPaired = (pk) => Boolean(loadZone()?.members?.[pk]);

function autoAccept(o) {
  if (!folderReady || !folder || !isPaired(o.pubkey)) return false;
  acceptOffer(o, o.files.map((f) => f.id), folder);
  return true;
}

function el(tag, attrs = {}, ...children) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (k === "class") e.className = v;
    else if (k.startsWith("on")) e.addEventListener(k.slice(2), v);
    else if (v !== null && v !== undefined) e.setAttribute(k, v);
  }
  for (const c of children) e.append(c instanceof Node ? c : String(c ?? ""));
  return e;
}

function human(n) {
  if (n === null || n === undefined) return "size unknown";
  const units = ["B", "KB", "MB", "GB"];
  let i = 0;
  while (n >= 1000 && i < units.length - 1) { n /= 1000; i++; }
  return i ? `${n.toFixed(1)} ${units[i]}` : `${n} B`;
}

function randomId(n, alphabet = "abcdefghjkmnpqrstuvwxyz23456789") {
  return [...crypto.getRandomValues(new Uint8Array(n))].map((b) => alphabet[b % alphabet.length]).join("");
}

function aliasName() {
  let name = localStorage.getItem(LS_ALIAS);
  if (!name) { name = `Browser ${randomId(4, "ABCDEFGHJKLMNPQRSTUVWXYZ23456789")}`; localStorage.setItem(LS_ALIAS, name); }
  return name;
}

const spaced = (code) => `${code.slice(0, 3)} ${code.slice(3)}`;
const pageUrl = (params) => `${location.origin}${location.pathname}${params}`;

function showStatus(text) {
  $("#status").textContent = text;
  $("#status").classList.toggle("ready", text === "Online");
}

function showToast(message) {
  const node = $("#toast");
  if (!node) return;
  node.textContent = message;
  node.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { node.hidden = true; }, 3200);
}

// -- pairing --------------------------------------------------------------

function showPairState(text) {
  $("#pair-state").textContent = text;
}

function renderPairRequest() {
  const box = $("#pair-requests");
  box.replaceChildren();
  if (!pendingPair) return;
  box.append(el("div", { class: "card offer" },
    el("div", { class: "name" }, `${pendingPair.name} wants to pair with this browser`),
    el("div", { class: "meta" }, "Accept only if you expected this device to connect."),
    el("div", { class: "row" },
      el("button", { class: "primary", type: "button", onclick: () => answerPair(true) }, "Accept"),
      el("button", { class: "danger", type: "button", onclick: () => answerPair(false) }, "Decline"))));
}

function answerPair(accept) {
  pendingPair = null;
  renderPairRequest();
  wire.answerPair(accept);
  if (accept) showPairState("Pairing …");
}

function showHostCode() {
  const code = newPairCode();
  const url = pageUrl(`#pair=${code}`);
  $("#pair-code-show").textContent = spaced(code);
  $("#pair-url").textContent = url;
  $("#pair-url").href = url;
  const qr = qrcode(0, "M");
  qr.addData(url);
  qr.make();
  const svg = new DOMParser().parseFromString(qr.createSvgTag(4, 2), "image/svg+xml");
  $("#pair-qr").replaceChildren(document.importNode(svg.documentElement, true));
  $("#pair-host").hidden = false;
  showPairState("Waiting for the other device to enter this code.");
  wire.openPairing(code, "host");
}

function hideHostCode() {
  $("#pair-host").hidden = true;
  wire.closePairing();
}

function joinWithCode(raw) {
  const code = String(raw).replace(/\D/g, "");
  if (code.length !== 6) { showPairState("Enter the 6-digit code shown on the other device."); return; }
  showPairState("Connecting …");
  wire.openPairing(code, "joiner");
}

function renderZoneState() {
  const zone = loadZone();
  $("#leave-zone").hidden = !zone;
  if ($("#pair-state").textContent) return;
  showPairState(zone
    ? `Paired${zone.host ? ` via ${zone.host}` : ""}. This browser is in your paired devices.`
    : "No paired devices yet. Show or enter a code to reach Handshake on another network.");
}

// -- status, offers -------------------------------------------------------

function renderOffers() {
  const box = $("#offers");
  box.replaceChildren();
  $("#offers-section").hidden = offers.length === 0;
  for (const o of offers) {
    const selectable = o.files.length > 1;
    const off = unchecked.get(o.id) || new Set();
    unchecked.set(o.id, off);
    const items = el("ul", { class: selectable ? "files selectable" : "files" });
    for (const f of o.files) {
      const label = `${f.name} (${human(f.size)})`;
      if (!selectable) { items.append(el("li", {}, label)); continue; }
      const cb = el("input", { type: "checkbox", "data-file": f.id, onchange: (ev) => {
        if (ev.target.checked) off.delete(f.id); else off.add(f.id);
      } });
      cb.checked = !off.has(f.id);
      items.append(el("li", {}, el("label", {}, cb, " ", label)));
    }
    const answer = (accept, ids) => acceptOffer(o, accept ? ids : []);
    const everyFile = o.files.map((f) => f.id);
    const chosen = () => everyFile.filter((id) => !off.has(id));
    box.append(el("div", { class: "card offer" },
      el("div", { class: "name" }, `${o.from} wants to send`),
      el("div", { class: "meta" }, `${o.via === "relay" ? "Via encrypted relays" : "Direct WebRTC"} · ${human(o.total_size)}`),
      items,
      el("div", { class: "row" },
        el("button", { class: "primary", type: "button", disabled: canReceiveToFolder() ? undefined : "",
           onclick: () => answer(true, everyFile) }, selectable ? "Accept all" : "Accept"),
        selectable ? el("button", { type: "button", "data-action": "accept-selected",
          disabled: canReceiveToFolder() ? undefined : "", onclick: () => {
          const ids = chosen();
          if (ids.length) answer(true, ids); else answer(false);
        } }, "Accept selected") : "",
        el("button", { class: "danger", type: "button", onclick: () => answer(false) }, "Decline")),
      canReceiveToFolder() ? "" : el("p", { class: "hint" },
        "Receiving needs Chrome, Edge or Opera: files are written straight to a folder you choose.")));
  }
}

// Accepting picks the folder first: the picker must open inside the click, so the
// call starts synchronously. Files then stream into that folder, never into memory.
async function acceptOffer(o, ids, known = null) {
  let dir = known || (folderReady ? folder : null);
  if (!dir && ids.length) {
    try {
      dir = await window.showDirectoryPicker({ mode: "readwrite", id: "finnshare" });
    } catch {
      dir = null;                                         // picker cancelled
    }
  }
  wire.answer(o.id, Boolean(dir), ids, dir);
  offers = offers.filter((x) => x.id !== o.id);
  unchecked.delete(o.id);
  renderOffers();
  if (dir) addLog(`Saving ${ids.length} file(s) from ${o.from} into “${dir.name}”`);
}

// -- devices and sending --------------------------------------------------

function refreshDevices() {
  devices = wire ? wire.members() : [];
  nearbyList = wire ? wire.nearby() : [];
  renderDevices();
}

function renderNetwork() {
  const state = wire ? wire.network() : "checking";
  $("#nearby-hint").textContent = {
    checking: "Looking for devices on this network …",
    on: "",
    unavailable: "Nearby is off: this browser cannot read its network address, so only paired devices appear.",
  }[state];
}

function ago(ms) {
  const s = Math.max(0, (Date.now() - ms) / 1000);
  if (s < 90) return "just now";
  if (s < 5400) return `${Math.round(s / 60)} min ago`;
  if (s < 129600) return `${Math.round(s / 3600)} h ago`;
  return `${Math.round(s / 86400)} d ago`;
}

function hueOf(text) {
  let h = 0;
  for (const ch of text) h = (h * 31 + ch.codePointAt(0)) % 360;
  return h;
}

// Rings around "you": up to six on the inner ring, the rest on the outer one.
function ringPosition(i, total) {
  const ring = i < 6 ? 0 : 1;
  const count = ring ? total - 6 : Math.min(total, 6);
  const index = ring ? i - 6 : i;
  return { ring, angle: (index * 360) / count + (ring ? 30 : 0) };
}

// Where a device sits on the radar: paired devices, and nearby ones that share the
// Wi-Fi or are close by, sit on the inner ring; the rest on the outer one.
function layout(items) {
  const inner = items.filter((d) => !d.nearby || d.lan || (d.rtt != null && d.rtt < 20));
  const outer = items.filter((d) => !inner.includes(d));
  const at = new Map();
  inner.forEach((d, i) => at.set(d, { ring: 0, angle: (i * 360) / inner.length }));
  outer.forEach((d, i) => at.set(d, { ring: 1, angle: (i * 360) / outer.length + 30 }));
  return at;
}

function reachLabel(d) {
  if (!d.online) return `Last seen ${ago(d.seen)}`;
  if (!d.nearby) return d.reach === "relay" ? "Via relays" : "Available";
  if (d.reach === "relay") return "Via relays";
  if (d.lan) return d.rtt != null ? `On your Wi-Fi · ${d.rtt} ms` : "On your Wi-Fi";
  return d.rtt != null ? `Same network · ${d.rtt} ms` : "Same network";
}

function renderDevices() {
  const box = $("#devices");
  const grid = $("#device-grid");
  box.replaceChildren();
  if (grid) grid.replaceChildren();
  const select = $("#text-target");
  const previous = select.value;
  select.replaceChildren();
  const meAvatar = el("div", { class: "avatar" });
  meAvatar.innerHTML = iconFor(localKind());
  box.append(el("div", { class: "me" },
    meAvatar,
    el("div", { class: "name" }, alias),
    el("div", { class: "meta" }, "This device")));

  const items = [
    ...devices.map((d) => ({ ...d, nearby: false })),
    ...nearbyList.map((d) => ({ ...d, nearby: true })),
  ];
  const sendable = items.filter((d) => d.online);
  deviceByPk = new Map(sendable.map((d) => [d.pubkey, d]));

  // The text target lists only devices that are online right now; with none,
  // the control is disabled and says why, instead of showing an empty dropdown.
  select.disabled = sendable.length === 0;
  $("#text-form button[type=submit]").disabled = sendable.length === 0;
  if (!sendable.length) select.append(el("option", { value: "" }, "No device nearby yet"));
  for (const d of sendable) select.append(el("option", { value: d.pubkey }, d.reach === "relay" ? `${d.name} (via relays)` : d.name));

  const all = [...items];

  const makeNode = (d) => {
    const avatar = el("div", { class: "avatar" });
    avatar.innerHTML = iconFor(d.kind);
    const node = el("div", { class: [
          d.online ? "device card drop" : "device offline",
          d.nearby ? "nearby" : "",
          d.reach === "relay" ? "relay" : "",
        ].join(" ").replace(/\s+/g, " ").trim() },
        avatar,
        el("div", { class: "name" }, d.name),
        el("div", { class: "meta" }, reachLabel(d)));
    if (d.online) {
      makeDropTarget(node, d, (files) => sendTo(d, files));
    } else {
      node.title = "Offline. It appears here as soon as its page is open.";
    }
    return node;
  };

  // Devices sit evenly around the circle; six fit on the radar, the rest go below.
  const onRadar = all.slice(0, 6);
  onRadar.forEach((d, i) => {
    const node = makeNode(d);
    const angle = (-90 + (i * 360) / onRadar.length) * Math.PI / 180;
    node.style.setProperty("--x", `${(50 + 31 * Math.cos(angle)).toFixed(2)}%`);
    node.style.setProperty("--y", `${(50 + 31 * Math.sin(angle)).toFixed(2)}%`);
    box.append(node);
  });
  const extras = all.slice(6);
  if (grid) {
    grid.hidden = extras.length === 0;
    for (const d of extras) grid.append(makeNode(d));
  }
  if (previous && deviceByPk.has(previous)) select.value = previous;
  renderNetwork();
  renderPending();
}

// Direct when the device is reachable on the local link; otherwise the user is asked
// before anything goes through the encrypted relays.
function sendTo(d, files) {
  if (d.reach !== "relay") return sendFiles(d, files, "direct");
  const total = files.reduce((sum, f) => sum + f.file.size, 0);
  const ok = window.confirm(
    `${d.name} cannot be reached directly right now.\n\n` +
    `Send ${files.length} file(s), ${human(total)}, through encrypted relays instead? ` +
    "It is slower, and the relays see when and how much is sent, never the contents.");
  if (ok) sendFiles(d, files, "relay");
}

function hasFiles(ev) {
  return Boolean(ev.dataTransfer && Array.from(ev.dataTransfer.types || []).includes("Files"));
}

let pendingPick = null;

function chooseFiles(action) {
  pendingPick = action;
  const input = $("#pick-files");
  input.value = "";
  try {
    if (typeof input.showPicker === "function") {
      input.showPicker();
      return;
    }
  } catch (_) { /* fall back to a normal click */ }
  input.click();
}

function pickFilesFor(device) {
  chooseFiles((files) => sendTo(device, files));
}

function updateDropViewHint() {
  const online = [...deviceByPk.values()];
  const hint = $("#drop-view-hint");
  if (!hint) return;
  if (!online.length) hint.textContent = "Drop files anywhere to keep them ready on this device.";
  else if (online.length === 1) hint.textContent = "Drop the files anywhere to send them.";
  else hint.textContent = "Drop the files onto a device below.";
}

function endDragUI() {
  clearTimeout(dragTimer);
  dragTimer = null;
  dropViewCount = -1;
  const view = $("#drop-view");
  if (view) view.hidden = true;
  document.querySelectorAll(".drop-target.over, .device.over").forEach((node) => node.classList.remove("over"));
}

function dropTargetCard(device) {
  const avatar = el("div", { class: "avatar" });
  avatar.innerHTML = iconFor(device.kind);
  const card = el("div", { class: "drop-target" },
    avatar,
    el("span", { class: "name" }, device.name),
    el("span", { class: "meta" }, reachLabel(device)),
    el("span", { class: "drop-label" }, "Drop here"));
  let depth = 0;
  card.addEventListener("dragenter", (ev) => {
    if (!hasFiles(ev)) return;
    ev.preventDefault();
    ev.stopPropagation();
    depth += 1;
    card.classList.add("over");
    $("#drop-view-hint").textContent = `Drop to send to ${device.name}`;
  });
  card.addEventListener("dragover", (ev) => {
    if (!hasFiles(ev)) return;
    ev.preventDefault();
    ev.stopPropagation();
    ev.dataTransfer.dropEffect = "copy";
    card.classList.add("over");
    $("#drop-view-hint").textContent = `Drop to send to ${device.name}`;
  });
  card.addEventListener("dragleave", (ev) => {
    if (!hasFiles(ev)) return;
    depth = Math.max(0, depth - 1);
    if (depth === 0) {
      card.classList.remove("over");
      updateDropViewHint();
    }
  });
  card.addEventListener("drop", async (ev) => {
    if (!hasFiles(ev)) return;
    ev.preventDefault();
    ev.stopPropagation();
    const dt = ev.dataTransfer;
    card.classList.remove("over");
    await handleDroppedFiles(dt, device);
  });
  return card;
}

function renderDropTargets() {
  const box = $("#drop-targets");
  box.replaceChildren();
  updateDropViewHint();
  const online = [...deviceByPk.values()];
  if (!online.length) {
    box.append(el("div", { class: "target-empty" }, "No device nearby yet."));
    return;
  }
  for (const d of online) box.append(dropTargetCard(d));
}

function showDropView() {
  const view = $("#drop-view");
  const online = [...deviceByPk.values()];
  if (view.hidden || dropViewCount !== online.length) {
    dropViewCount = online.length;
    renderDropTargets();
  }
  view.hidden = false;
}

function makeDropTarget(card, device, onFiles) {
  card.setAttribute("role", "button");
  card.setAttribute("aria-label", `Send files to ${device.name}`);
  card.tabIndex = 0;
  const pick = () => pickFilesFor(device);
  card.addEventListener("click", pick);
  card.addEventListener("keydown", (ev) => {
    if (ev.key === "Enter" || ev.key === " ") { ev.preventDefault(); pick(); }
  });
}

function queueFiles(files) {
  const entries = files.map((f, i) => ({
    id: `q${Date.now()}-${i}-${randomId(4)}`,
    file: f.file,
    path: f.path || f.file.name,
  }));
  pendingQueue.push(...entries);
  saveQueue();
  renderPending();
  return entries;
}

async function saveQueue() {
  try {
    const rows = [];
    for (const entry of pendingQueue) {
      rows.push({ id: entry.id, name: entry.file.name || entry.path, type: entry.file.type || "", data: await entry.file.arrayBuffer() });
    }
    await kv("readwrite", (store) => store.put(rows, "pending-queue"));
  } catch (_) { /* memory only */ }
}

async function loadQueue() {
  try {
    const rows = await kv("readonly", (store) => store.get("pending-queue"));
    if (Array.isArray(rows)) {
      pendingQueue = rows.map((row) => ({
        id: row.id || `q${Date.now()}-${randomId(4)}`,
        path: row.name || "file",
        file: new File([row.data], row.name || "file", { type: row.type || "" }),
      }));
    }
  } catch (_) { pendingQueue = []; }
  renderPending();
}

function removeQueued(entries) {
  const ids = new Set(entries.map((entry) => entry.id));
  pendingQueue = pendingQueue.filter((entry) => !ids.has(entry.id));
  saveQueue();
  renderPending();
}

function renderPending() {
  const box = $("#pending");
  if (!box) return;
  box.replaceChildren();
  box.hidden = pendingQueue.length === 0;
  if (box.hidden) return;
  const online = [...deviceByPk.values()];
  const head = el("div", { class: "pending-head" },
    el("span", { class: "pending-title" }, pendingQueue.length === 1 ? "1 file saved locally" : `${pendingQueue.length} files saved locally`));
  if (online.length) {
    head.append(el("button", { type: "button", class: "pending-send", onclick: sendPending }, "Send"));
  }
  box.append(head);
  const list = el("div", { class: "pending-list" });
  for (const entry of pendingQueue) {
    const icon = el("span");
    icon.innerHTML = FILE_ICON;
    const name = entry.path || entry.file.name;
    list.append(el("div", { class: "pending-file" },
      icon,
      el("span", { class: "pending-name" }, name),
      el("span", { class: "pending-size" }, human(entry.file.size)),
      el("button", { type: "button", class: "pending-remove", "aria-label": `Remove ${name}`, onclick: () => removeQueued([entry]) }, "×")));
  }
  box.append(list);
}

function sendPending() {
  const online = [...deviceByPk.values()];
  if (!online.length) {
    showToast("No device nearby yet. Files stay saved locally.");
    return;
  }
  const entries = [...pendingQueue];
  if (online.length === 1) {
    removeQueued(entries);
    sendTo(online[0], entries);
    return;
  }
  pendingSheetFiles = entries.map((entry) => ({ file: entry.file, path: entry.path }));
  pendingSheetEntries = entries;
  renderFileTargets(pendingSheetFiles, pendingSheetEntries);
  openSheet("files-overlay");
}

function renderFileTargets(files, entries = []) {
  pendingSheetFiles = files;
  pendingSheetEntries = entries;
  const box = $("#files-targets");
  box.replaceChildren();
  const online = [...deviceByPk.values()];
  const total = files.reduce((sum, f) => sum + f.file.size, 0);
  $("#files-hint").textContent = online.length
    ? `Choose a device for ${files.length} ${files.length === 1 ? "file" : "files"} (${human(total)}).`
    : "No device is online right now.";
  if (!online.length) {
    box.append(el("div", { class: "target-empty" }, "Open Handshake Web on another device, or pair one across networks."));
    return;
  }
  for (const d of online) {
    const avatar = el("div", { class: "avatar" });
    avatar.innerHTML = iconFor(d.kind);
    box.append(el("button", { type: "button", class: "target-row", onclick: () => {
      const chosenFiles = pendingSheetFiles;
      const chosenEntries = pendingSheetEntries;
      pendingSheetFiles = [];
      pendingSheetEntries = [];
      closeSheet("files-overlay");
      if (chosenEntries.length) removeQueued(chosenEntries);
      if (chosenFiles.length) sendTo(d, chosenFiles);
    } },
      avatar,
      el("span", { class: "target-text" },
        el("span", { class: "name" }, d.name),
        el("span", { class: "meta" }, reachLabel(d)))));
  }
}

function openFiles() {
  chooseFiles((files) => {
    const online = [...deviceByPk.values()];
    if (!online.length) {
      queueFiles(files);
      showToast("Saved locally. Files stay ready until a device is nearby.");
      return;
    }
    if (online.length === 1) {
      sendTo(online[0], files);
      return;
    }
    const entries = queueFiles(files);
    renderFileTargets(files, entries);
    openSheet("files-overlay");
  });
}

async function handleDroppedFiles(dt, device = null) {
  const files = await filesFromDrop(dt);
  endDragUI();
  if (!files.length) {
    showToast("No files found in the drop.");
    return;
  }
  if (device) {
    sendTo(device, files);
    return;
  }
  const online = [...deviceByPk.values()];
  if (online.length === 1) {
    sendTo(online[0], files);
    return;
  }
  if (online.length > 1) {
    const entries = queueFiles(files);
    renderFileTargets(files, entries);
    openSheet("files-overlay");
    return;
  }
  queueFiles(files);
  showToast("Saved locally. Files stay ready until a device is nearby.");
}

// Folders arrive as directory entries; walk them to keep relative paths.
async function filesFromDrop(dt) {
  if (!dt) return [];
  const plain = [];
  try {
    for (const item of (dt.items || [])) {
      if (item.kind !== "file") continue;
      try {
        const file = item.getAsFile ? item.getAsFile() : null;
        if (file) plain.push({ file, path: file.name || "file" });
      } catch (_) { /* try the next item */ }
    }
  } catch (_) { /* fall back to dt.files */ }
  if (!plain.length) {
    try { plain.push(...[...(dt.files || [])].map((f) => ({ file: f, path: f.name || "file" }))); } catch (_) { /* no files */ }
  }
  let entries = [];
  try {
    entries = dt.items ? [...dt.items].map((i) => {
      try { return i.kind === "file" && i.webkitGetAsEntry ? i.webkitGetAsEntry() : null; } catch (_) { return null; }
    }).filter(Boolean) : [];
  } catch (_) { entries = []; }
  const dirs = entries.filter((entry) => entry.isDirectory);
  if (!dirs.length) return plain;
  const out = plain.slice();
  async function walk(entry, prefix) {
    if (entry.isFile) {
      const file = await new Promise((res, rej) => entry.file(res, rej));
      out.push({ file, path: prefix + file.name });
    } else if (entry.isDirectory) {
      const reader = entry.createReader();
      for (;;) {
        const batch = await new Promise((res, rej) => reader.readEntries(res, rej));
        if (!batch.length) break;
        for (const e of batch) await walk(e, `${prefix}${entry.name}/`);
      }
    }
  }
  for (const entry of entries) {
    if (entry.isFile && plain.length) continue;
    try { await walk(entry, ""); } catch (_) { /* skip an unreadable entry */ }
  }
  return out.length ? out : plain;
}

function sendFiles(device, files, via) {
  const total = files.reduce((s, f) => s + f.file.size, 0);
  addLog(`Handing over ${files.length} file(s), ${human(total)} to ${device.name}${via === "relay" ? " via encrypted relays" : ""} …`);
  try {
    wire.sendFiles(device.pubkey, files, device.name, via);
  } catch (e) {
    addLog(`Sending to ${device.name} failed: ${e.message}`);
    showToast(`Sending to ${device.name} failed: ${e.message}`);
  }
}

// -- jobs -----------------------------------------------------------------

function renderJobs() {
  const box = $("#jobs");
  box.replaceChildren();
  const list = [...jobs.entries()].reverse().slice(0, 10);
  box.hidden = list.length === 0;
  if (!list.length) return;
  for (const [id, j] of list) {
    let done = 0, size = 0;
    for (const f of j.files.values()) { done += f.done; size += f.size; }
    const label = { running: "sending…", waiting: "waiting for acceptance", done: "sent",
                    failed: "failed", cancelled: "cancelled" }[j.state] || j.state;
    const items = j.info.items || [];
    const title = items.length === 1 ? items[0] : `${items.length || 1} items`;
    const detail = j.error ? `${label}: ${j.error}` : `${label} · ${j.info.to || "device"}`;
    const icon = el("span", { class: "job-icon" });
    icon.innerHTML = FILE_ICON;
    const row = el("div", { class: `job card ${j.state}` },
      el("div", { class: "job-main" },
        icon,
        el("div", { class: "job-text" },
          el("span", { class: "what" }, title),
          el("span", { class: "state" }, detail))),
      size ? el("progress", { max: size, value: done }) : "");
    if (["running", "waiting"].includes(j.state)) {
      row.append(el("button", { type: "button", onclick: () => wire.cancel(id) }, "Cancel"));
    }
    box.append(row);
  }
}

function onJobEvent(ev) {
  if (ev.event === "job_started") {
    jobs.set(ev.job, { info: ev.info, files: new Map(), state: "waiting" });
    if (jobs.size > 50) jobs.delete(jobs.keys().next().value);
  }
  const j = jobs.get(ev.job);
  if (!j) return;
  switch (ev.event) {
    case "progress": j.state = "running"; j.files.set(ev.file, { done: ev.done, size: ev.size }); break;
    case "job_done": j.state = "done"; break;
    case "job_failed": j.state = "failed"; j.error = ev.error; break;
    case "job_cancelled": j.state = "cancelled"; break;
  }
  renderJobs();
}

// -- events and history ---------------------------------------------------

function addLog(content) {
  const log = $("#log");
  log.prepend(el("li", {}, el("time", {}, new Date().toLocaleTimeString()), content));
  while (log.children.length > 200) log.lastChild.remove();
}

function onEvent(ev) {
  switch (ev.event) {
    case "connected":
      showStatus("Online");
      refreshDevices();
      break;
    case "devices":
      refreshDevices();
      renderZoneState();
      break;
    case "network":
      renderNetwork();
      refreshDevices();
      break;
    case "pair_waiting":
      showPairState(`Connected to ${ev.name}. Waiting for it to accept …`);
      break;
    case "pair_request":
      pendingPair = { name: ev.name };
      openSheet("pair-overlay");
      renderPairRequest();
      addLog(`${ev.name} asked to pair`);
      break;
    case "paired":
      $("#pair-code").value = "";
      showPairState(`Paired with ${ev.name}. This device stays in your zone.`);
      renderZoneState();
      addLog(`Paired with ${ev.name}`);
      break;
    case "pair_done":
      hideHostCode();
      showPairState(`Paired with ${ev.name || "the other device"}. Devices stay in your zone.`);
      renderZoneState();
      addLog(`Paired with ${ev.name || "a device"}`);
      break;
    case "pair_declined":
      hideHostCode();
      pendingPair = null;
      renderPairRequest();
      showPairState("Pairing declined.");
      break;
    case "pair_expired":
      hideHostCode();
      showPairState("The code expired. Show a new one to pair.");
      break;
    case "pair_lost":
      showPairState("Connection to the other device was lost. Try again.");
      break;
    case "offer":
      if (autoAccept(ev.offer)) {
        addLog(`${ev.offer.from} sent ${ev.offer.files.length} item(s); writing to “${folder.name}”`);
        break;
      }
      offers.push(ev.offer);
      renderOffers();
      addLog(`${ev.offer.from} wants to send ${ev.offer.files.length} item(s)`);
      break;
    case "offer_withdrawn":
      offers = offers.filter((o) => o.id !== ev.id);
      renderOffers();
      break;
    case "file_saved":
      addLog(`saved ${ev.file} from ${ev.from} (${human(ev.size)})`);
      break;
    case "message":
      addLog(`${ev.kind === "url" ? "Link" : "Text"} from ${ev.from}: ${ev.text}`);
      break;
    case "job_started":
    case "progress":
    case "job_done":
    case "job_failed":
    case "job_cancelled":
      onJobEvent(ev);
      if (ev.event === "job_failed") {
        addLog(`sending failed: ${ev.error}`);
        showToast(`Sending failed: ${ev.error}`);
      }
      break;
    case "error":
      addLog(`Error: ${ev.message}`);
      showToast(ev.message);
      break;
  }
}

// -- sheets ---------------------------------------------------------------

const SHEETS = ["send-overlay", "pair-overlay", "folder-overlay", "activity-overlay", "files-overlay"];

function openSheet(id) {
  for (const other of SHEETS) {
    if (other === id) continue;
    const layer = document.getElementById(other);
    if (layer) layer.hidden = true;
  }
  const layer = document.getElementById(id);
  if (!layer) return;
  layer.hidden = false;
  document.body.classList.add("sheet-open");
  const focusTarget = layer.querySelector("input:not([hidden]), textarea, select, button");
  if (focusTarget) setTimeout(() => { try { focusTarget.focus({ preventScroll: true }); } catch (_) {} }, 0);
}

function closeSheet(id) {
  const layer = document.getElementById(id);
  if (!layer || layer.hidden) return;
  layer.hidden = true;
  if (!SHEETS.some((name) => !document.getElementById(name)?.hidden)) {
    document.body.classList.remove("sheet-open");
  }
  if (id === "pair-overlay") {
    const host = $("#pair-host");
    if (host && !host.hidden) hideHostCode();
    showPairState("");
    renderZoneState();
  }
}

// -- installable app ------------------------------------------------------

// The service worker lets the page open offline and be installed; the button
// shows only when the browser offers installing (Chrome, Edge, Android).
function setUpInstall() {
  if ("serviceWorker" in navigator) navigator.serviceWorker.register("sw.js").catch(() => {});
  let prompt = null;
  const button = $("#install");
  window.addEventListener("beforeinstallprompt", (ev) => {
    ev.preventDefault();
    prompt = ev;
    button.hidden = false;
  });
  button.addEventListener("click", async () => {
    if (!prompt) return;
    prompt.prompt();
    await prompt.userChoice.catch(() => {});
    prompt = null;
    button.hidden = true;
  });
  window.addEventListener("appinstalled", () => { button.hidden = true; });
}

// -- init -----------------------------------------------------------------

function init() {
  setUpInstall();
  alias = aliasName();
  document.querySelectorAll(".alias").forEach((e) => { e.textContent = `“${alias}”`; });
  showStatus("connecting …");

  const nameInput = $("#alias-input");
  nameInput.value = alias;
  nameInput.addEventListener("change", () => {
    const name = nameInput.value.trim().slice(0, 40);
    if (!name) { nameInput.value = alias; return; }
    alias = name;
    localStorage.setItem(LS_ALIAS, name);
    showStatus("Online");
    wire.setAlias(name);
    refreshDevices();
  });
  setInterval(refreshDevices, 60000);                     // keeps "last seen" fresh
  $("#open-send").addEventListener("click", () => openSheet("send-overlay"));
  $("#open-pair").addEventListener("click", () => openSheet("pair-overlay"));
  $("#open-pair-inline").addEventListener("click", () => openSheet("pair-overlay"));
  $("#open-folder").addEventListener("click", () => openSheet("folder-overlay"));
  $("#open-activity").addEventListener("click", () => openSheet("activity-overlay"));
  $("#open-files").addEventListener("click", openFiles);
  $("#pick-files").addEventListener("change", () => {
    const input = $("#pick-files");
    const files = [...input.files].map((f) => ({ file: f, path: f.name }));
    input.value = "";
    const action = pendingPick;
    pendingPick = null;
    if (files.length && action) action(files);
  });
  const keepDragView = () => {
    clearTimeout(dragTimer);
    dragTimer = setTimeout(endDragUI, 2000);
  };
  window.addEventListener("dragenter", (ev) => {
    if (!hasFiles(ev)) return;
    ev.preventDefault();
    showDropView();
    keepDragView();
  });
  window.addEventListener("dragover", (ev) => {
    if (!hasFiles(ev)) return;
    ev.preventDefault();
    ev.dataTransfer.dropEffect = "copy";
    if ($("#drop-view").hidden) showDropView();
    keepDragView();
  });
  window.addEventListener("dragleave", (ev) => {
    if (!hasFiles(ev)) return;
    keepDragView();
  });
  const dropView = $("#drop-view");
  dropView.addEventListener("dragover", (ev) => {
    if (!hasFiles(ev)) return;
    ev.preventDefault();
    ev.dataTransfer.dropEffect = "copy";
    keepDragView();
  });
  dropView.addEventListener("drop", async (ev) => {
    if (!hasFiles(ev)) return;
    if (ev.target.closest && ev.target.closest(".drop-target")) return;
    ev.preventDefault();
    ev.stopPropagation();
    await handleDroppedFiles(ev.dataTransfer);
  });
  window.addEventListener("drop", async (ev) => {
    if (!hasFiles(ev)) return;
    ev.preventDefault();
    await handleDroppedFiles(ev.dataTransfer);
  });
  document.addEventListener("dragend", endDragUI);
  document.querySelectorAll("[data-close]").forEach((button) => {
    button.addEventListener("click", () => closeSheet(button.dataset.close));
  });
  document.querySelectorAll(".sheet-layer").forEach((layer) => {
    layer.addEventListener("click", (ev) => { if (ev.target === layer) closeSheet(layer.id); });
  });
  document.addEventListener("keydown", (ev) => {
    if (ev.key !== "Escape") return;
    const open = SHEETS.find((id) => !document.getElementById(id)?.hidden);
    if (open) closeSheet(open);
  });
  $("#pair-show").addEventListener("click", showHostCode);
  $("#folder-choose").addEventListener("click", chooseFolder);
  $("#folder-allow").addEventListener("click", allowFolder);
  $("#folder-forget").addEventListener("click", forgetFolder);
  refreshFolder();
  loadQueue();
  $("#pair-cancel").addEventListener("click", () => { hideHostCode(); showPairState(""); renderZoneState(); });
  $("#pair-join").addEventListener("submit", (ev) => {
    ev.preventDefault();
    joinWithCode($("#pair-code").value);
  });
  $("#leave-zone").addEventListener("click", () => {
    wire.leaveZone();
    addLog("This device left its zone");
    renderZoneState();
    refreshDevices();
  });
  $("#text-form").addEventListener("submit", (ev) => {
    ev.preventDefault();
    const pk = $("#text-target").value;
    if (!pk) { addLog("No device selected"); return; }
    const select = $("#text-target");
    const label = select.selectedOptions[0].textContent;
    const text = $("#text").value.trim();
    if (!text) return;
    const target = deviceByPk.get(pk);
    wire.sendText(pk, text, label, target?.reach === "relay" ? "relay" : "direct");
    $("#text").value = "";
  });

  renderOffers();
  renderJobs();
  renderDevices();
  renderZoneState();

  wire = createWire({ alias, onEvent });
  if (new URLSearchParams(location.search).has("debug")) window.finnshare = { wire };   // test hook
  window.addEventListener("pagehide", () => { wire.leave(); });

  // Keys must exist before any room is joined, so join first; a pairing link (QR code)
  // then prefills the code and starts pairing at once.
  const link = location.hash.match(/pair=(\d{6})/);
  if (link) history.replaceState(null, "", location.pathname);
  wire.join()
    .then(() => {
      showStatus("Online");
      refreshDevices();
      renderZoneState();
      if (link) {
        openSheet("pair-overlay");
        $("#pair-code").value = link[1];
        joinWithCode(link[1]);
      }
    })
    .catch((e) => showStatus(`Could not join: ${e.message}`));
}

init();
