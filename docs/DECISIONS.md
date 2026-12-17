# FinnShare – Komponentenentscheidungen

Leitregel: **Erst messen/interoperabel testen, dann austauschen.** Bestehende
Backends bleiben Fallback, bis ein Ersatz auf realer Hardware nachweisbar
mindestens dieselbe Interoperabilität erreicht.

| Funktion | Entscheidung jetzt | Fallback / Kandidat | Begründung |
|---|---|---|---|
| AirDrop | Owly v0.5.0 Adapter (omdrop-discoverable Helper oder native `owly radio up`), Modus-/Hardware-Diagnose | alter Helper-Vertrag bleibt nutzbar; alte `omdrop-owl 0.1.0`-Paketierung entfernt | Owly 0.5.0 ist aktuelles stabiles Release (2026-12-02), MIT, unterstützt Shared/Exclusive/Active-Monitor/Concurrent und echtes `owly doctor` |
| Quick Share | MultiDrop-Backend bleibt Standard; `open-quickshare`/`rqs_lib` v0.21.0 als optionaler separater Bridge-Prozess (`engine = rqs/auto`) implementiert | Baseline-Fallback bleibt | Samsung-Sonderfälle/mDNS/BLE/QR der Baseline erhalten; rqs_lib ist experimentell und braucht erst Hardwaretests (Pixel/Xiaomi/Samsung/Windows 11) |
| LocalSend | eigenes Backend nach Protokoll v2.2 | offizielle App als Interop-Referenz | kein zweites App-Frontend; LAN-Fallback ohne Spezialhardware |
| AirPlay senden | doubletake v0.5.0 (separater Prozess) + PipeWire-RAOP | doubletake v0.7.0 / ThrowBeam alsEvaluationskandidaten | bestehender stabiler Pfad bleibt; Maintainer-Sicherheitshinweis dokumentiert |
| AirPlay empfangen | UxPlay 1.73.7 (Bild+Ton), Shairport Sync 5.8.2 optional (Audio) | – | Receiver-Manager erzwingt ein aktives Profil (Port-/Dienstkonflikt) |
| Web/PWA | vorhandene Web-Edition/Web-UI behalten | PairDrop/FilePizza als UX-Referenz | Browser-Bridge/TURN später mit eigener Sicherheitsprüfung |
| Geräte-Identität | Gruppierung nur bei gleichem Name **und** gleicher Adresse; sonst getrennte Einträge | spätere verifizierte Identität via Protokoll-ID | verhindert Versehen-Mergen zweier Geräte |
| AirDrop-Firewall | `tools/finnshare-firewall-awdl.sh`: nur TCP 8771 auf `awdl0` | manuelle nftables-Regel | kein pauschales Deaktivieren der Firewall |
| Übersetzung/Locale | `LC_ALL=C` nur im `nmcli`-Kindprozess + tolerantes Parsen | NetworkManager-D-Bus (spätere Option) | globale Prozessumgebung bleibt unverändert (Issue #39 / PR #38) |

## Bewusst zurückgestellte Punkte

- **`rqs_lib`-Hardwarevergleich**: Adapter/Bridge sind eingebunden, aber ohne
  reale Gerätevergleichstests bleibt die Baseline Standard.
- **TURN/Relay-Fallback der Webedition**: nur mit sichtbarer Zustimmung/Kosten;
  Browser↔FinnShare-Pairing ist dagegen umgesetzt (Einmalcode, Bestätigung,
  kurzlebiges Token, Upload-only-Sendepfad, `/pair`-Seite, CLI `finnshare pair`).
- **Kontakt-/Google-Konto-Vertrauensmodi**: nicht implementiert, keine
  Identität vortäuschen.
- **AirPlay Mehrfachziele**: deaktiviert, bis Synchronisation/Stabilität real
  getestet ist.
