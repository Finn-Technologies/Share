# Owly-PR-Prüfung (17.12.2026)

Geprüft wurden die offenen Pull Requests im Repository
`https://github.com/t4t5/owly` (Stand: 17.12.2026, 23 offene PRs) im Hinblick
auf Geräteunterstützung und relevante Verbesserungen für die in FinnShare
gepinnte Owly-Version v0.5.0 (`9d4b0fe23ba0625922eb500115093a0d738da749`).
**Alle PRs sind offen und nicht in v0.5.0 enthalten; der Pin bleibt
unverändert, bis ein PR upstream gemergt und auf Zielhardware getestet ist.**

## Empfehlung: nach Merge zeitnah übernehmen/prüfen

| PR | Thema | Bewertung für FinnShare |
|---|---|---|
| [#174](https://github.com/t4t5/owly/pull/174) | AWDL: mehrbyteige `rx_mcs`-Masken in `put_ht_capabilities` korrekt kodieren | Kleiner, klar abgegrenzter Bugfix (+32/−1) mit Roundtrip-Tests für 1–4 Streams; behebt Abschneiden auf 1 Byte und passt zum Parser. Guter Kandidat für einen späteren Pin, sobald gemergt. |
| [#172](https://github.com/t4t5/owly/pull/172) | Verbindung nach Fehlerantwort schließen | Verhindert 60-s-Idle-Hänger bei Fehlern in `head`/`route`/`body`/`discover`/`ask`/`start_upload`/`upload`; relevant für schnellere Fehlerbehandlung und weniger hängende Jobs. Kleiner Fix, nach Merge prüfen. |
| [#167](https://github.com/t4t5/owly/pull/167) | NetworkManager-`unmanaged`-Status im Exclusive-Modus erhalten | Wichtig für dedizierte Zweitadapter: verhindert, dass Teardown `managed=0` überschreibt, NM die MAC randomisiert und sich die IPv6-/mDNS-Identität ändert. Nach Merge prüfen, besonders für Multi-Adapter-Setups. |
| [#168](https://github.com/t4t5/owly/pull/168) | `owly send --json` für Desktop-Frontends | Maschinenlesbare Events (`accepted`, `progress`, `delivered`, `declined`, `failed`) statt stderr-Progress-Parsing; passt zur Adapter-Architektur. Nach Merge als optionale Erkennung/Umstellung prüfen, nicht voraussetzen (v0.5.0 hat es nicht). |
| [#142](https://github.com/t4t5/owly/pull/142) | Automatisch die am wenigsten störende getestete WLAN-Karte wählen | Nützlich auf Systemen mit mehreren Karten (z. B. integriertes iwlwifi + USB-Adapter); verhindert unnötiges Trennen der Host-Verbindung. Größerer Eingriff (+426/−45), nach Merge mit unserer Modus-/Hardware-Diagnose abgleichen. |
| [#144](https://github.com/t4t5/owly/pull/144) | Optionale Desktop-Benachrichtigungen für `owly receive --notify` | Für FinnShare selbst nicht nötig, da der Daemon bereits Benachrichtigungen und native Offer-Fenster steuert; nur als Referenz/Upstream-Verhalten interessant. |

## Geräteunterstützung: Kandidaten, aber hardware-/umfangsabhängig

| PR | Thema | Bewertung für FinnShare |
|---|---|---|
| [#171](https://github.com/t4t5/owly/pull/171) | 5-GHz-Concurrent-Modus auf Intel AX211 (`8086:7740`) + iwlwifi-5-GHz-Injection-Fix | Größter Gerätegewinn für moderne Intel-Systeme (+453/−5, 13 Dateien), aber hardware-spezifisch (AX211/Arrow Lake, Kernel/Firmware-abhängig) und experimentell. Erst nach Merge und echten AirDrop-Tests in beide Richtungen berücksichtigen. |
| [#149](https://github.com/t4t5/owly/pull/149) | 5-GHz-Unicast vom MT7922 (`14c3:0616`) mit Stock-`mt7921e` | Relevant für MediaTek-Systeme, aber sehr groß (+822/−23) und mit neuen `drivers.toml`-Einstellungen; gleiche Zurückhaltung wie bei Concurrent-Profilen: nach Merge nur mit Gerätetests. |
| [#138](https://github.com/t4t5/owly/pull/138) | Unix-Socket-`Air`-Backend (`radio_link`), 2×2-VHT-80-MHz-TLV, Pufferung | Architektonisch interessant (+639/−17), aber ersetzt/erweitert die Radio-Anbindung; für FinnShare erst nach upstream Merge und eigener Integrationsprüfung relevant, nicht als Fork-Patch. |
| [#136](https://github.com/t4t5/owly/pull/136), [#165](https://github.com/t4t5/owly/pull/165) | `test-card`-Berichte RTL8852BE bzw. TP-Link Archer TX20U Nano | Reine Hardwareberichte/`drivers.toml`-Doku; kein Code-Risiko, können nach Merge als Referenz für unterstützte Adapter dienen. |
| [#156](https://github.com/t4t5/owly/pull/156), [#131](https://github.com/t4t5/owly/pull/131), [#102](https://github.com/t4t5/owly/pull/102) | rtw88-Zell-/Rate-/Pacing-Fixes, iwlwifi-No-ACK-Fix | Betreffen konkrete Chipsätze (RTL8812BU/8822BU, AX210+); Verbesserungen für Stabilität/Durchsatz, aber nur nach Merge und passender Hardware testbar. |
| [#121](https://github.com/t4t5/owly/pull/121) | Rohe HCI-Advertisements ohne BlueZ (ChromeOS/Floss) | Nur für Systeme ohne BlueZ relevant; auf FinnOS mit BlueZ normalerweise nicht nötig. Nach Merge beobachten. |

## Nicht relevant / nur Upstream

- [#176](https://github.com/t4t5/owly/pull/176) (README-Link TuxDrop),
  [#173](https://github.com/t4t5/owly/pull/173) (NixOS-Moduloption
  `driversSettings`), [#170](https://github.com/t4t5/owly/pull/170)
  (SELinux-Doku), [#169](https://github.com/t4t5/owly/pull/169)
  (MT7612U-40-MHz-Monitor), [#140](https://github.com/t4t5/owly/pull/140),
  [#141](https://github.com/t4t5/owly/pull/141),
  [#143](https://github.com/t4t5/owly/pull/143),
  [#130](https://github.com/t4t5/owly/pull/130) (Upstream-Tests/Experimente).

## Fazit

Der Pin auf Owly v0.5.0 bleibt. Nach einem Upstream-Merge sind **#174, #172,
#167** die kleinsten sinnvollen Robustheitsgewinne, **#168** und **#142** die
nützlichsten Adapter-/Multi-Adapter-Verbesserungen; **#171** und **#149**
sind die wichtigsten Geräte-/5-GHz-Kandidaten, benötigen aber echte
Hardwaretests. Keine PRs werden lokal geforkt oder ungeprüft übernommen.
