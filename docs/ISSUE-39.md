# Abgleich: MultiDrop Issue #39 (AirDrop improvements)

Issue: <https://github.com/digitaldanis/multidrop/issues/39> (offen, Stand 2026-12-16).
Getestete Hardware des Reporters: Lenovo Yoga 7 16AGP11, Realtek RTL8922AE
(`10ec:8922`, Treiber `rtw89_8922ae`), Ubuntu 26.04, Kernel 7.0.

Owly-Pin: **v0.5.0**, Commit `9d4b0fe23ba0625922eb500115093a0d738da749`
(Release 2026-12-02; nicht starr 0.5.0 aus dem Issue übernommen, sondern
aktuelles stabiles Release geprüft und reproduzierbar gepinnt).

| # | Anforderung aus Issue #39 | Umsetzung im Fork | Rest / Hardwaretest |
|---|---|---|---|
| 1 | Owly aktualisieren | Adapter `airdrop_radio.py` nutzt Owly-Helper (`/usr/lib/omdrop/omdrop-discoverable`) oder fallback native `owly` CLI v0.5.0; Version ≥0.5.0 wird geprüft; Buildskript `tools/build-owly.sh` pinnt Tag+Commit | Installation auf Zielsystem + reale Tests NOT RUN |
| 1b | Build-Fehler `libev.a` ohne `libm` | alter `build-omdrop-owl.sh` (omdrop-owl 0.1.0) entfernt; Owly 0.5.0 baut über eigenes `packaging/package.sh` (Cargo, kein libev) | Build auf Fedora/Ubuntu muss der Nutzer ausführen; Skript bereit |
| 2 | Automatische Radio-Moduswahl | Modus kommt aus Owly (`owly doctor`/Probe); `airdrop_policy.py` klassifiziert shared/concurrent/exclusive/active-monitor, erklärt Folgen und kennzeichnet Concurrent als experimentell; `allow_untested`/Überschreibungen via `/etc/owly/drivers.toml` berücksichtigt | reale Moduswahl auf Hardware NOT RUN |
| 3 | WLAN-Koexistenz | Shared/Concurrent = `keeps_wifi: true`; Kanalwechsel nur im Shared-Modus bei AP außerhalb 6/44/149; Concurrent/Exclusive nie Kanalwechsel | WLAN-Recovery real NOT RUN |
| 4 | GUI-/CLI-Parität, kein erzwungenes `--switch-channel` | Desktop-App startet `finnshare airdrop run --minutes N` ohne `--switch-channel`; CLI entscheidet per Policy, ob `--switch-channel` überhaupt einen `WifiPin` startet | GUI-Test mit Display NOT RUN |
| 5 | NetworkManager-Lokalisierung (PR #38) | `LC_ALL=C` nur im `nmcli`-Kindprozess (`_run`), `restore_script` setzt `LC_ALL=C` für Timer-nmcli; `parse_scan` akzeptiert zusätzlich `oui`/`si`/`sim` etc.; Regressionstests | reale französische Locale NOT RUN (Unit-Test PASS) |
| 6 | Session-Lifecycle & Fehlerbereinigung | `run_session` räumt Radio/Wifi im `finally` auf; Session-Log wird bei neuem Start geleert (`append=False`), alte Fehler erscheinen nicht erneut; Radio-Start prüft „bereits in Benutzung“ | UI-Test NOT RUN |
| 7 | Diagnose (Version, Chip, Treiber, Modus, Einschränkungen) | `finnshare airdrop doctor [--json]` und `finnshare doctor`; Desktop-Menü „AirDrop-Diagnose“; klare Meldungen für fehlende Hardware/Berechtigungen/Firewall/Kanal/Version | Anzeige auf Zielsystem prüfen |
| 8 | Transferabschluss im Concurrent-Modus | Discovery und Transfer werden getrennt bewertet; Concurrent überall `experimental`; UI-Dialog + Doctor nennen ungelösten Transferabschluss; kein „vollständig unterstützt“ | **OFFEN** – RTL8922AE Transfertest in beide Richtungen NOT RUN |
| 9 | RTL8922AE-Profil dokumentieren | Profil unten dokumentiert; keine Übertragung auf andere Karten | NOT RUN |
| 10 | `FinnShare Doctor` ohne Änderungen | `finnshare doctor`, `finnshare airdrop doctor`, `finnshare airplay receivers`; alle read-only, ändern keine WLAN-Konfiguration | Smoke-Test PASS (ohne Owly-Hardware) |

## RTL8922AE-Testprofil (aus dem Issue, ungeprüft)

- Rechner: Lenovo Yoga 7 16AGP11
- WLAN: Realtek RTL8922AE (Wi-Fi 7), `10ec:8922`, Treiber `rtw89_8922ae`
- Kernel im Bericht: 7.0.0-48-generic, Ubuntu 26.04, GNOME/Wayland
- Interface-Kombination laut Issue:
  `{managed} <= 1, {P2P-client, P2P-GO} <= 1, total <= 2, #channels <= 2`
- Concurrent-Zielzustand: `wlo1` managed (Kanal 12), `owlygo0` P2P-GO
  (Kanal 6), `owlymon0` Monitor/AWDL, `awdl0` virtuell.
- Erforderlich: `/etc/owly/drivers.toml`-Eintrag für `rtw89_8922ae` mit
  Concurrent-Modus; **Discovery funktioniert laut Issue, Dateitransfer bleibt
  unvollständig**.

## Weitere GitHub-Punkte

- PR #38: Fix übernommen (eigene Implementierung, nicht blind kopiert).
- PR #6 (native Android-App): nicht in Desktop-Umfang übernommen; separates
  Projekt, Interop laut PR unverifiziert.
- Issue #27 (iOS Safari lokale IP/selbstsigniertes TLS): kein eigener
  DNS-/Zertifikatsdienst; Dokumentation verweist auf LocalSend-Fallback.
- Issue #30: Fix bereits im Upstream-Stand enthalten, Regressionstests laufen.
- Issue #34 (Windows Code-Signing): nicht Teil des FinnOS-Desktop-MVP.
