//! FinnShare rqs_lib bridge: Quick Share through open-quickshare's core
//! library as a separate JSON-lines process.
//!
//!   finnshare-rqs-bridge serve --name NAME --port PORT --dir DIR
//!                              [--no-ble] [--invisible]
//!
//! Commands (stdin, one JSON object per line):
//!   {"cmd":"discover","timeout":3}
//!   {"cmd":"send","id":...,"name":...,"address":...,"port":...,"files":[...],"ble":false}
//!   {"cmd":"accept","id":...,"accept":true}
//!   {"cmd":"stop"}
//! Events (stdout) are JSON objects with "type": ready|device|device_lost|
//! devices|offer|event.

use std::collections::HashMap;
use std::io::{self, Write};
use std::path::{Path, PathBuf};
use std::time::Duration;

use anyhow::Result;
use rqs_lib::channel::{ChannelMessage, Message, TransferAction, TransferKind};
use rqs_lib::hdl::info::TransferPayload;
use rqs_lib::{OutboundPayload, SendInfo, TransferState, Visibility, RQS};
use serde_json::{json, Value};
use tokio::io::{AsyncBufReadExt, BufReader};
use tokio::sync::{broadcast, mpsc};

fn emit(v: Value) {
    println!("{v}");
    let _ = io::stdout().flush();
}

fn parse_args() -> (String, u32, PathBuf, bool, bool) {
    let mut name = "FinnShare".to_string();
    let mut port: u32 = 0;
    let mut dir = PathBuf::from(".");
    let mut visible = true;
    let mut ble = true;
    let mut args = std::env::args().skip(1);
    if args.next().as_deref() != Some("serve") {
        eprintln!("usage: finnshare-rqs-bridge serve --name NAME --port PORT --dir DIR [--no-ble] [--invisible]");
        std::process::exit(2);
    }
    while let Some(a) = args.next() {
        match a.as_str() {
            "--name" => name = args.next().unwrap_or_else(|| "FinnShare".into()),
            "--port" => port = args.next().and_then(|v| v.parse().ok()).unwrap_or(0),
            "--dir" => dir = PathBuf::from(args.next().unwrap_or_else(|| ".".into())),
            "--no-ble" => {
                ble = false;
                std::env::set_var("PACKET_BLE_SEND", "off");
            }
            "--invisible" => visible = false,
            _ => {}
        }
    }
    (name, port, dir, visible, ble)
}

fn device_from_info(info: &rqs_lib::EndpointInfo) -> Option<Value> {
    let id = info.id.clone();
    if id.is_empty() {
        return None;
    }
    let address = info.ip.clone().unwrap_or_else(|| "0.0.0.0".into());
    let port: u32 = info.port.as_deref().and_then(|p| p.parse().ok()).unwrap_or(0);
    let transport = if info.ble_addr.is_some() { "ble" } else { "lan" };
    let name = info
        .name
        .clone()
        .unwrap_or_else(|| format!("Quick Share {}", id));
    let device_type = info.rtype.as_ref().map(|t| format!("{t:?}"));
    Some(json!({
        "id": id,
        "name": name,
        "address": address,
        "port": port,
        "device_type": device_type,
        "transport": transport,
    }))
}

fn metadata_files(meta: &Option<rqs_lib::hdl::info::TransferMetadata>) -> (Vec<String>, Option<String>, u64, String) {
    let Some(m) = meta else {
        return (Vec::new(), None, 0, String::new());
    };
    let files = match &m.payload {
        Some(TransferPayload::Files(v)) => v.clone(),
        _ => Vec::new(),
    };
    let text = match &m.payload {
        Some(TransferPayload::Text(t)) => Some(t.clone()),
        Some(TransferPayload::Url(u)) => Some(u.clone()),
        _ => m.payload_preview.clone(),
    };
    let from = m
        .source
        .as_ref()
        .map(|s| s.name.clone())
        .unwrap_or_else(|| "Quick Share peer".to_string());
    (files, text, m.total_bytes, from)
}

async fn handle_command(
    text: &str,
    send_ch: &mpsc::Sender<SendInfo>,
    msg_sender: &broadcast::Sender<ChannelMessage>,
    devices: &HashMap<String, Value>,
) -> bool {
    let Ok(cmd) = serde_json::from_str::<Value>(text) else {
        return false;
    };
    match cmd["cmd"].as_str().unwrap_or("") {
        "discover" => {
            // Discovery runs continuously once started; reply with what we have.
            let list: Vec<Value> = devices.values().cloned().collect();
            emit(json!({"type": "devices", "devices": list}));
            let wait = cmd["timeout"].as_f64().unwrap_or(2.0);
            let _ = wait;
        }
        "send" => {
            let id = cmd["id"].as_str().unwrap_or("job").to_string();
            let name = cmd["name"].as_str().unwrap_or("FinnShare").to_string();
            let address = cmd["address"].as_str().unwrap_or("").to_string();
            let port = cmd["port"].as_u64().unwrap_or(53318);
            let ble = cmd["ble"].as_bool().unwrap_or(false);
            let files: Vec<String> = cmd["files"]
                .as_array()
                .map(|a| a.iter().filter_map(|v| v.as_str().map(String::from)).collect())
                .unwrap_or_default();
            let info = SendInfo {
                id: id.clone(),
                name,
                addr: format!("{address}:{port}"),
                ob: OutboundPayload::Files(files),
                ble,
            };
            if let Err(e) = send_ch.send(info).await {
                emit(json!({"type": "event", "event": "failed", "job": id, "error": e.to_string()}));
            } else {
                emit(json!({"type": "event", "event": "waiting", "job": id}));
            }
        }
        "accept" => {
            let id = cmd["id"].as_str().unwrap_or("").to_string();
            let accept = cmd["accept"].as_bool().unwrap_or(false);
            let action = if accept {
                TransferAction::ConsentAccept
            } else {
                TransferAction::ConsentDecline
            };
            let _ = msg_sender.send(ChannelMessage {
                id,
                msg: Message::Lib { action },
            });
        }
        "stop" => return true,
        _ => {}
    }
    false
}

fn handle_channel(cm: ChannelMessage) {
    let id = cm.id.clone();
    let Message::Client(mc) = cm.msg else {
        return;
    };
    let outbound = mc.kind == TransferKind::Outbound;
    let job = if outbound { Some(id.clone()) } else { None };
    let state = mc.state.clone().unwrap_or(TransferState::Initial);
    let (files, text, total, from) = metadata_files(&mc.metadata);
    let pin = mc
        .metadata
        .as_ref()
        .and_then(|m| m.pin_code.clone());
    match state {
        TransferState::WaitingForUserConsent => {
            if outbound {
                if let Some(p) = pin {
                    emit(json!({"type": "event", "event": "pin", "job": job, "pin": p}));
                }
            } else {
                emit(json!({
                    "type": "offer", "id": id, "from": from,
                    "files": files, "text": text, "total_size": total,
                    "pin": pin,
                }));
            }
        }
        TransferState::SendingFiles | TransferState::ReceivingFiles => {
            if let Some(m) = &mc.metadata {
                let file = files.first().cloned().unwrap_or_default();
                emit(json!({
                    "type": "event", "event": "progress", "job": job,
                    "file": file, "done": m.ack_bytes, "size": m.total_bytes,
                }));
            }
        }
        TransferState::Finished => {
            if outbound {
                emit(json!({"type": "event", "event": "done", "job": job, "files": files.len()}));
            } else {
                if let Some(m) = &mc.metadata {
                    if let Some(paths) = &m.saved_paths {
                        for p in paths {
                            let name = Path::new(p)
                                .file_name()
                                .and_then(|n| n.to_str())
                                .unwrap_or(p)
                                .to_string();
                            emit(json!({
                                "type": "event", "event": "file_received",
                                "file": name, "path": p,
                            }));
                        }
                    }
                }
                emit(json!({"type": "event", "event": "session_done", "files": files.len()}));
            }
        }
        TransferState::Rejected => {
            emit(json!({"type": "event", "event": "rejected", "job": job, "id": id}));
        }
        TransferState::Cancelled => {
            emit(json!({"type": "event", "event": "cancelled", "job": job, "id": id}));
        }
        TransferState::Disconnected => {
            if outbound {
                emit(json!({"type": "event", "event": "failed", "job": job,
                            "error": "disconnected"}));
            }
        }
        _ => {}
    }
}

#[tokio::main]
async fn main() -> Result<()> {
    let (name, port, dir, visible, _ble) = parse_args();
    let visibility = if visible {
        Visibility::Visible
    } else {
        Visibility::Invisible
    };
    let mut rqs = RQS::new(visibility, Some(port), Some(dir), Some(name));
    let (send_ch, mut _ble_rx) = rqs.run().await?;
    let (disc_tx, mut disc_rx) = broadcast::channel::<rqs_lib::EndpointInfo>(64);
    rqs.discovery(disc_tx)?;
    let msg_sender = rqs.message_sender.clone();
    let mut msg_rx = rqs.message_sender.subscribe();
    let bound_port = rqs.port_number.unwrap_or(port);
    emit(json!({"type": "ready", "port": bound_port}));

    let stdin = BufReader::new(tokio::io::stdin());
    let mut lines = stdin.lines();
    let mut devices: HashMap<String, Value> = HashMap::new();
    loop {
        tokio::select! {
            line = lines.next_line() => {
                match line {
                    Ok(Some(text)) => {
                        if handle_command(&text, &send_ch, &msg_sender, &devices).await {
                            break;
                        }
                    }
                    _ => break,
                }
            }
            ev = disc_rx.recv() => {
                if let Ok(info) = ev {
                    let id = info.id.clone();
                    if info.present == Some(false) {
                        devices.remove(&id);
                        emit(json!({"type": "device_lost", "id": id}));
                    } else if let Some(dev) = device_from_info(&info) {
                        devices.insert(id, dev.clone());
                        emit(json!({"type": "device", "device": dev}));
                    }
                }
            }
            ev = msg_rx.recv() => {
                if let Ok(cm) = ev {
                    handle_channel(cm);
                }
            }
        }
    }
    let _ = tokio::time::timeout(Duration::from_secs(5), rqs.stop()).await;
    Ok(())
}
