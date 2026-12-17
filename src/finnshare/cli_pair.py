"""`finnshare pair`: couple a local browser via one-time code/QR.

The daemon issues a single-use code; the browser requests access; the CLI
shows the request and only after an explicit yes/no creates a short-lived
bridge session token (which the browser receives from its long-poll)."""

from __future__ import annotations

import asyncio
import json
import sys
import time

from finnshare.backends.quickshare.qr import terminal_qr
from finnshare.config import Config
from finnshare.core import TransferError


async def command(args, cfg: Config) -> int:
    from finnshare.daemon import socket_path
    from finnshare.daemon.client import DaemonClient
    client = await DaemonClient.connect(socket_path(cfg))
    if client is None:
        raise TransferError("finnshared is not running (start it with "
                            "`finnshared` or `systemctl --user start finnshared`)")
    async with client:
        if args.revoke:
            res = await client.post("/api/bridge/admin/revoke", {})
            print(f"revoked {res.get('revoked', 0)} bridge session(s)")
            return 0
        if args.status:
            status = await client.get("/api/bridge/admin/pair/pending")
            if args.json:
                print(json.dumps(status, ensure_ascii=False, indent=2))
            else:
                print(f"pairing active: {status.get('pairing_active')}, "
                      f"pending: {len(status.get('pending') or [])}, "
                      f"sessions: {len(status.get('sessions') or [])}")
                for s in status.get("sessions") or []:
                    print(f"  {s['browser']} ({s['origin']}) – expires in {s['expires_in']}s")
            return 0
        if not sys.stdin.isatty():
            print("stdin is not a terminal; pairing needs visible confirmation",
                  file=sys.stderr)
            return 2
        data = await client.post("/api/bridge/admin/pair/start",
                                 {"minutes": args.minutes})
        code, url = data["code"], data["url"]
        print(terminal_qr(url), flush=True)
        print(f"Pairing code: {code}\nOpen in a browser on this device: {url}\n"
              f"Waiting up to {args.wait:.0f}s for a browser request…", flush=True)
        deadline = time.time() + args.wait
        while time.time() < deadline:
            status = await client.get("/api/bridge/admin/pair/pending")
            pending = status.get("pending") or []
            if pending:
                req = pending[0]
                print(f"\nBrowser request:\n  {req['browser']}\n  origin: {req['origin']}",
                      flush=True)
                answer = await asyncio.to_thread(
                    input, "Allow this browser? [y/N] ")
                allow = answer.strip().lower() in ("y", "yes", "j", "ja")
                res = await client.post("/api/bridge/admin/pair/decide", {
                    "request_id": req["request_id"], "allow": allow,
                    "minutes": args.minutes})
                if res.get("allowed"):
                    print(f"Paired: {res['browser']} for {res['minutes']} minutes.",
                          flush=True)
                    return 0
                print("Declined.", flush=True)
                return 1
            if not status.get("pairing_active"):
                break
            await asyncio.sleep(0.4)
        print("Pairing code expired or no browser requested access.", file=sys.stderr)
        return 1
