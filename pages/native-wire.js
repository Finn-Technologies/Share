// Hidden local transport page for the native finn-share-ui.
// Wireweave stays transport-only; the visible UI lives in Qt/QML.
// Chunks are read/written through strictly bounded QWebChannel methods.
import { createWire } from "./wire.js";
import qrcode from "./vendor/qrcode-generator.js";

const storage = new Map();
let bridge = null;
let wire = null;
let alias = "FinnOS";
let started = false;

const memoryStorage = {
  getItem(key) { return storage.has(key) ? storage.get(key) : null; },
  setItem(key, value) {
    storage.set(key, String(value));
    if (bridge) bridge.saveStorage(String(key), String(value));
  },
  removeItem(key) {
    storage.delete(key);
    if (bridge) bridge.saveStorage(String(key), "");
  },
  clear() {
    for (const key of [...storage.keys()]) memoryStorage.removeItem(key);
  },
};
try {
  Object.defineProperty(window, "localStorage", { value: memoryStorage, configurable: true });
} catch (_) { /* keep browser storage if it cannot be replaced */ }

function call(method, ...args) {
  return new Promise((resolve, reject) => {
    try {
      bridge[method](...args, (result) => resolve(result));
    } catch (e) {
      reject(e);
    }
  });
}

function b64ToBuf(b64) {
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return bytes.buffer;
}

function bufToB64(bytes) {
  let bin = "";
  for (let i = 0; i < bytes.length; i += 8192) {
    bin += String.fromCharCode(...bytes.subarray(i, i + 8192));
  }
  return btoa(bin);
}

class NativeFile {
  constructor(id, name, size) {
    this.id = id;
    this.name = name;
    this.size = size;
  }
  slice(start, end) {
    const id = this.id;
    const from = Math.max(0, start);
    const to = Math.min(this.size, end);
    return {
      arrayBuffer: async () => {
        const b64 = await call("readFileChunk", id, from, to - from);
        if (!b64) throw new Error("cannot read " + this.name);
        return b64ToBuf(b64);
      },
    };
  }
}

class NativeDir {
  async getFileHandle(name, options = {}) {
    if (!options || !options.create) {
      const exists = await call("receiveNameExists", String(name || ""));
      if (!exists) {
        const err = new Error("file not found");
        err.name = "NotFoundError";
        throw err;
      }
      return {
        createWritable: async () => {
          throw new Error("file already exists");
        },
      };
    }
    const raw = await call("beginReceiveFile", String(name || ""));
    const res = JSON.parse(raw || "{}");
    if (res.error) {
      const err = new Error(res.error);
      err.name = "NotAllowedError";
      throw err;
    }
    const id = res.id;
    return {
      createWritable: async () => ({
        write: async (buf) => {
          const bytes = buf instanceof Uint8Array ? buf : new Uint8Array(buf);
          const ok = await call("writeReceiveChunk", id, bufToB64(bytes));
          if (!ok) throw new Error("write failed");
        },
        close: async () => {
          const out = JSON.parse((await call("closeReceiveFile", id)) || "{}");
          if (out.error) throw new Error(out.error);
        },
        abort: async () => {
          await call("abortReceiveFile", id).catch(() => {});
        },
      }),
    };
  }
}

const nativeDir = new NativeDir();

function eventJson(event, extra = {}) {
  try {
    bridge.event(JSON.stringify({ event, ...extra }));
  } catch (_) { /* bridge closed while shutting down */ }
}

function publishState() {
  if (!wire) return;
  try {
    eventJson("wire_state", {
      pubkey: wire.pubkey(),
      network: wire.network(),
      members: wire.members(),
      nearby: wire.nearby(),
      zone: wire.zoneState(),
      transport: wire.transportStatus(),
    });
  } catch (e) {
    eventJson("wire_error", { message: String(e && e.message || e) });
  }
}

function handleEvent(ev) {
  if (!ev || typeof ev !== "object") return;
  try {
    bridge.event(JSON.stringify(ev));
  } catch (_) { return; }
  if (ev.event === "devices" || ev.event === "connected" || ev.event === "network") {
    publishState();
  } else if (ev.event === "paired" || ev.event === "pair_done" || ev.event === "zone") {
    setTimeout(publishState, 250);
  }
}

function start() {
  if (started) return;
  started = true;
  wire = createWire({ alias, onEvent: handleEvent });
  wire.join().then(() => {
    eventJson("wire_ready", { pubkey: wire.pubkey(), network: wire.network() });
    publishState();
    setInterval(publishState, 3000);
  }).catch((e) => eventJson("wire_error", { message: String(e && e.message || e) }));
}

window.finnNative = {
  startTransport() { start(); },
  setAlias(name) {
    alias = String(name || "").trim().slice(0, 40) || "FinnOS";
    if (wire) wire.setAlias(alias);
  },
  setFiles(listJson) {
    try {
      const list = JSON.parse(listJson || "[]");
      filesById.clear();
      for (const f of list) {
        filesById.set(String(f.id), f);
      }
    } catch (_) { /* ignore malformed list */ }
  },
  sendFiles(pubkey, label, via, filesJson) {
    try {
      const list = JSON.parse(filesJson || "[]");
      const entries = list.map((f) => ({
        path: f.name,
        file: new NativeFile(String(f.id), String(f.name), Number(f.size) || 0),
      }));
      return wire.sendFiles(String(pubkey), entries, String(label || ""), via === "relay" ? "relay" : "direct");
    } catch (e) {
      eventJson("wire_error", { message: String(e && e.message || e) });
      return null;
    }
  },
  answerOffer(id, accept, fileIdsJson) {
    let ids = [];
    try { ids = JSON.parse(fileIdsJson || "[]"); } catch (_) { ids = []; }
    wire.answer(String(id), Boolean(accept), ids, nativeDir);
  },
  cancel(id) { if (wire) wire.cancel(String(id)); },
  openPairing(code, role) { if (wire) wire.openPairing(String(code), String(role)); },
  answerPair(ok) { if (wire) wire.answerPair(Boolean(ok)); },
  closePairing() { if (wire) wire.closePairing(); },
  leaveZone() { if (wire) wire.leaveZone(); },
  revokeMember(pk) { if (wire && wire.revokeMember(String(pk))) publishState(); },
  qrDataUrl(text) {
    try {
      const qr = qrcode(0, "M");
      qr.addData(String(text));
      qr.make();
      const svg = qr.createSvgTag({ cellSize: 4, margin: 2 });
      return "data:image/svg+xml;base64," + btoa(unescape(encodeURIComponent(svg)));
    } catch (_) {
      return "";
    }
  },
};

// Filled by setFiles; readFileChunk in C++ owns the actual local file read.
const filesById = new Map();

new QWebChannel(qt.webChannelTransport, (channel) => {
  bridge = channel.objects.bridge;
  bridge.storageGet("finnshare-zone", (value) => {
    if (value) storage.set("finnshare-zone", value);
    // C++ restores the remaining storage and then calls startTransport();
    eventJson("wire_bridge_ready", {});
  });
});
