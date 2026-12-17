import QtQuick
import QtQuick.Window
import FinnUI 1.0

FinnApplicationWindow {
    id: win

    width: (FinnLaunchWidth > 0 ? FinnLaunchWidth : 720)
    height: (FinnLaunchHeight > 0 ? FinnLaunchHeight : 640)
    minimumWidth: 420
    minimumHeight: 460
    appTitle: "FinnShare"
    pageTitle: Ctrl.mode === "airplay" ? "AirPlay" : "Teilen"
    navItems: []
    showSidebarSearch: false

    property string deviceFilter: ""
    property bool pairingOpen: false
    property string joinCode: ""
    property bool dragActive: false
    property var offerSelection: ({})
    property string lastOfferId: ""
    property bool qrScrolled: false

    headerActions: [
        Item {
            width: 22
            height: 32
            Image {
                anchors.centerIn: parent
                width: 22
                height: 22
                sourceSize.width: 22
                sourceSize.height: 22
                source: "qrc:/icons/finnshare.svg"
                fillMode: Image.PreserveAspectFit
            }
        },
        FinnButton {
            text: "Teilen"
            checked: Ctrl.mode === "share"
            onClicked: Ctrl.setMode("share")
        },
        FinnButton {
            text: "AirPlay"
            checked: Ctrl.mode === "airplay"
            onClicked: Ctrl.setMode("airplay")
        },
        FinnIconButton {
            iconName: "settings-03"
            tooltipText: "FinnOS-Einstellungen öffnen"
            onClicked: Ctrl.openSettings()
        }
    ]

    function formatBytes(n) {
        const v = Number(n || 0)
        if (v < 1024) return v + " B"
        if (v < 1024 * 1024) return (v / 1024).toFixed(1) + " KB"
        if (v < 1024 * 1024 * 1024) return (v / 1024 / 1024).toFixed(1) + " MB"
        return (v / 1024 / 1024 / 1024).toFixed(2) + " GB"
    }

    function filteredDevices() {
        const list = Ctrl.devices || []
        const q = deviceFilter.trim().toLowerCase()
        if (!q.length) return list
        return list.filter(d => String(d.name || "").toLowerCase().indexOf(q) >= 0)
    }

    function pathsFromUrls(urls) {
        const out = []
        for (let i = 0; i < urls.length; ++i) {
            let s = String(urls[i])
            if (s.indexOf("file://") === 0) {
                try { s = decodeURIComponent(s.substring(7)) } catch (e) { s = s.substring(7) }
            }
            if (s.length && out.indexOf(s) < 0) out.push(s)
        }
        return out
    }

    function selectedOfferIds(offer) {
        if (!offer) return []
        const ids = []
        for (let i = 0; i < offer.files.length; ++i) {
            const f = offer.files[i]
            if (offerSelection[f.id] !== false) ids.push(f.id)
        }
        return ids
    }

    function toggleOfferFile(id, checked) {
        const next = Object.assign({}, offerSelection)
        next[id] = checked
        offerSelection = next
    }

    onClosing: function(close) {
        if (Ctrl.activeTransfers || Ctrl.offers.length > 0) {
            close.accepted = false
            win.visible = false
            Ctrl.setBackgroundNotice(true)
        } else {
            Qt.quit()
        }
    }

    function maybeQuitOfferOnly() {
        if (Ctrl.offerOnly && Ctrl.offersLoaded && Ctrl.offers.length === 0) Qt.quit()
    }

    Component.onCompleted: {
        if (Ctrl.offerOnly) win.visible = false
    }

    Connections {
        target: Ctrl
        function onToast(message, severity) {
            if (message.length > 0) win.showToast(message, severity || "info")
        }
        function onCloseAfterBackgroundWork() {
            if (!win.visible) Qt.quit()
        }
        function onActivationRequested(mode, paths) {
            if (!Ctrl.offerOnly) {
                win.visible = true
                win.requestActivate()
            }
        }
        function onOfferOnlyChanged() {
            if (Ctrl.offerOnly) win.visible = false
        }
        function onChanged() {
            win.maybeQuitOfferOnly()
            if (Ctrl.qrSendActive) {
                if (!win.qrScrolled) {
                    win.qrScrolled = true
                    Qt.callLater(function() {
                        shareFlick.contentY = Math.max(0, shareFlick.contentHeight - shareFlick.height)
                    })
                }
            } else {
                win.qrScrolled = false
            }
        }
    }

    DropArea {
        anchors.fill: parent
        onEntered: win.dragActive = true
        onExited: win.dragActive = false
        onDropped: function(drop) {
            win.dragActive = false
            const paths = win.pathsFromUrls(drop.urls)
            if (paths.length > 0) Ctrl.addPaths(paths)
        }
    }

    Item {
        anchors.fill: parent

        // ---- Share mode -------------------------------------------------
        Flickable {
            id: shareFlick
            visible: Ctrl.mode === "share"
            anchors.fill: parent
            clip: true
            contentHeight: shareCol.implicitHeight + 8
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: shareCol
                width: shareFlick.width
                spacing: 10

                // File selection / drop area
                FinnGlassPanel {
                    width: parent.width
                    height: Ctrl.selectedFiles.length === 0 ? 148 : Math.min(240, filesCol.implicitHeight + 28)
                    radius: FinnTheme.radiusLg
                    fillColor: win.dragActive ? FinnTheme.withAlpha(FinnTheme.accent, 0.12) : FinnTheme.tile
                    borderColor: win.dragActive ? FinnTheme.accent : FinnTheme.hair
                    borderWidth: win.dragActive ? 1.25 : 0.5
                    Column {
                        id: filesCol
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 8

                        Row {
                            visible: Ctrl.selectedFiles.length === 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 10
                            FinnIcon { name: "files"; size: 24; anchors.verticalCenter: parent.verticalCenter; tint: FinnTheme.mute }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: win.dragActive ? "Loslassen zum Hinzufügen" : "Dateien oder Ordner hier ablegen"
                                color: FinnTheme.ink
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 15
                                font.weight: Font.Medium
                            }
                        }
                        Text {
                            visible: Ctrl.selectedFiles.length === 0
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: "LAN-Geräte (LocalSend, Quick Share, AirDrop) und gekoppelte Geräte über Internet"
                            color: FinnTheme.mute
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                        Row {
                            visible: Ctrl.selectedFiles.length === 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 8
                            FinnButton {
                                text: "Dateien auswählen"
                                variant: "primary"
                                iconName: "folder"
                                onClicked: Ctrl.pickFiles()
                            }
                            FinnButton {
                                text: "Ordner auswählen"
                                iconName: "folder-plus"
                                onClicked: Ctrl.pickFolder()
                            }
                        }

                        Row {
                            visible: Ctrl.selectedFiles.length > 0
                            width: parent.width
                            spacing: 8
                            Text {
                                width: Math.max(0, parent.width - addButtons.width - parent.spacing)
                                text: Ctrl.selectedFiles.length + " Datei(en) · " + win.formatBytes(Ctrl.selectedBytes)
                                color: FinnTheme.ink
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Row {
                                id: addButtons
                                spacing: 6
                                FinnButton { text: "Hinzufügen"; iconName: "plus"; onClicked: Ctrl.pickFiles() }
                                FinnButton { text: "Leeren"; variant: "ghost"; onClicked: Ctrl.clearFiles() }
                            }
                        }

                        Flickable {
                            visible: Ctrl.selectedFiles.length > 0
                            width: parent.width
                            height: Math.min(160, innerFiles.implicitHeight)
                            contentHeight: innerFiles.implicitHeight
                            clip: true
                            Column {
                                id: innerFiles
                                width: parent.width
                                spacing: 3
                                Repeater {
                                    model: Ctrl.selectedFiles
                                    delegate: Row {
                                        width: innerFiles.width
                                        height: 26
                                        spacing: 8
                                        FinnIcon {
                                            name: modelData.isDir ? "folder" : "file-text"
                                            size: 15
                                            tint: FinnTheme.mute
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            width: Math.max(0, parent.width - sizeLabel.width - removeBtn.width - 24)
                                            text: modelData.name
                                            color: FinnTheme.ink
                                            font.family: FinnTheme.fontFamily
                                            font.pixelSize: 12
                                            elide: Text.ElideMiddle
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            id: sizeLabel
                                            text: modelData.sizeText
                                            color: FinnTheme.mute
                                            font.family: FinnTheme.fontFamily
                                            font.pixelSize: 11
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        FinnIconButton {
                                            id: removeBtn
                                            iconName: "x"
                                            buttonSize: 24
                                            iconSize: 13
                                            tooltipText: "Entfernen"
                                            onClicked: Ctrl.removeFile(index)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Devices section
                Row {
                    width: parent.width
                    spacing: 8
                    Text {
                        text: "Geräte"
                        color: FinnTheme.ink
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 16
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    FinnSearchField {
                        width: Math.min(220, Math.max(120, parent.width - statusBadges.width - 160))
                        placeholderText: "Geräte suchen"
                        onTextEdited: (t) => win.deviceFilter = t
                    }
                    Row {
                        id: statusBadges
                        spacing: 6
                        anchors.verticalCenter: parent.verticalCenter
                        FinnBadge {
                            text: Ctrl.internetP2pEnabled
                                ? (Ctrl.wireConnected ? "P2P verbunden" : "P2P")
                                : "P2P aus"
                            tone: Ctrl.wireConnected ? "success" : "neutral"
                        }
                    }
                    FinnButton {
                        text: "Aktualisieren"
                        iconName: "refresh"
                        enabled: Ctrl.apiReachable
                        onClicked: { Ctrl.refreshDevices(true); Ctrl.refresh() }
                    }
                }

                Text {
                    visible: !Ctrl.apiReachable || Ctrl.wireError.length > 0
                    width: parent.width
                    text: !Ctrl.apiReachable ? "FinnShare-Dienst nicht erreichbar. Läuft finnshared?"
                        : ("Internet-P2P: " + Ctrl.wireError)
                    color: FinnTheme.warning
                    font.family: FinnTheme.fontFamily
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }

                FinnGlassPanel {
                    visible: (Ctrl.devices || []).length === 0
                    width: parent.width
                    height: 180
                    radius: FinnTheme.radiusLg
                    FinnEmptyState {
                        anchors.centerIn: parent
                        width: parent.width - 32
                        iconName: "internet"
                        headline: "Keine Geräte gefunden"
                        description: "Öffnen Sie FinnShare auf einem anderen Gerät im selben WLAN. Lokale Erkennung kann durch Client-Isolation, blockiertes Multicast oder eine Firewall verhindert werden."
                        actionText: "Erneut suchen"
                        onActionClicked: Ctrl.refreshDevices(true)
                    }
                }

                Column {
                    visible: (Ctrl.devices || []).length > 0
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: win.filteredDevices()
                        delegate: Rectangle {
                            width: shareCol.width
                            height: 64
                            radius: FinnTheme.radiusMd
                            color: Ctrl.selectedDeviceKey === modelData.key
                                ? FinnTheme.withAlpha(FinnTheme.accent, 0.11)
                                : (modelData.online === false ? FinnTheme.withAlpha(FinnTheme.tile, 0.5) : FinnTheme.tile)
                            border.color: Ctrl.selectedDeviceKey === modelData.key ? FinnTheme.accent : FinnTheme.hairSoft
                            border.width: 0.6

                            MouseArea {
                                anchors.fill: parent
                                enabled: modelData.online !== false
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Ctrl.selectDevice(modelData.key)
                                    if (Ctrl.selectedFiles.length > 0) Ctrl.requestSend(modelData.key)
                                }
                            }

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                spacing: 10
                                Rectangle {
                                    width: 34
                                    height: 34
                                    radius: 17
                                    color: FinnTheme.surfaceInput
                                    anchors.verticalCenter: parent.verticalCenter
                                    Text {
                                        anchors.centerIn: parent
                                        text: String(modelData.name || "?").substring(0, 1).toUpperCase()
                                        color: FinnTheme.ink
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 14
                                        font.weight: Font.Medium
                                    }
                                }
                                Column {
                                    width: Math.max(0, parent.width - 34 - actionBtn.width - 44)
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Text {
                                        width: parent.width
                                        text: modelData.name
                                        color: FinnTheme.ink
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 14
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }
                                    Row {
                                        spacing: 6
                                        Text {
                                            text: modelData.statusText
                                            color: modelData.reach === "relay" ? FinnTheme.warning : FinnTheme.mute
                                            font.family: FinnTheme.fontFamily
                                            font.pixelSize: 11
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Repeater {
                                            model: modelData.badges || []
                                            delegate: FinnBadge {
                                                text: modelData
                                                tone: "accent"
                                                implicitHeight: 18
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }
                                }
                                FinnButton {
                                    id: actionBtn
                                    text: "Senden"
                                    variant: "primary"
                                    enabled: modelData.online !== false && Ctrl.selectedFiles.length > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    onClicked: {
                                        Ctrl.selectDevice(modelData.key)
                                        Ctrl.requestSend(modelData.key)
                                    }
                                }
                            }
                        }
                    }
                }

                // Jobs / progress
                Column {
                    visible: (Ctrl.jobs || []).length > 0
                    width: parent.width
                    spacing: 6
                    Text {
                        text: "Übertragungen"
                        color: FinnTheme.ink
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 16
                        font.weight: Font.Medium
                    }
                    Repeater {
                        model: Ctrl.jobs
                        delegate: FinnGlassPanel {
                            width: shareCol.width
                            height: jobCol.implicitHeight + 20
                            radius: FinnTheme.radiusMd
                            Column {
                                id: jobCol
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 5
                                Row {
                                    width: parent.width
                                    spacing: 8
                                    Text {
                                        width: Math.max(0, parent.width - stateBadge.width - cancelBtn.width - 16)
                                        text: (modelData.items || []).join(", ") + " → " + modelData.to
                                        color: FinnTheme.ink
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    FinnBadge {
                                        id: stateBadge
                                        text: modelData.state === "done" ? "Fertig"
                                            : modelData.state === "failed" ? "Fehlgeschlagen"
                                            : modelData.state === "cancelled" ? "Abgebrochen"
                                            : modelData.state === "waiting" ? "Wartet" : "Läuft"
                                        tone: modelData.state === "done" ? "success"
                                            : modelData.state === "failed" ? "danger"
                                            : modelData.state === "running" ? "accent" : "neutral"
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    FinnButton {
                                        id: cancelBtn
                                        visible: modelData.state === "running" || modelData.state === "waiting"
                                        text: "Abbrechen"
                                        variant: "ghost"
                                        onClicked: Ctrl.cancelJob(modelData.id)
                                    }
                                }
                                Rectangle {
                                    width: parent.width
                                    height: 5
                                    radius: 3
                                    color: FinnTheme.surfaceInput
                                    Rectangle {
                                        width: parent.width * Math.max(0, Math.min(1,
                                            (modelData.size || 0) > 0 ? (modelData.done || 0) / modelData.size : 0))
                                        height: parent.height
                                        radius: 3
                                        color: FinnTheme.accent
                                    }
                                }
                                Text {
                                    visible: modelData.progressText.length > 0
                                    text: modelData.progressText || ""
                                    color: FinnTheme.mute
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 11
                                }
                                Text {
                                    visible: (modelData.error || "").length > 0
                                    width: parent.width
                                    text: modelData.error || ""
                                    color: FinnTheme.danger
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 11
                                    wrapMode: Text.Wrap
                                }
                            }
                        }
                    }
                }

                // Internet P2P pairing + browser actions
                Row {
                    width: parent.width
                    spacing: 8
                    FinnButton {
                        text: "Gerät koppeln"
                        iconName: "internet"
                        enabled: Ctrl.wireReady
                        onClicked: { win.pairingOpen = !win.pairingOpen; win.joinCode = "" }
                    }
                    FinnButton {
                        text: "Im Browser teilen (QR)"
                        enabled: Ctrl.selectedFiles.length > 0
                        onClicked: Ctrl.shareViaBrowser()
                    }
                    FinnButton {
                        text: "Quick Share QR"
                        enabled: Ctrl.selectedFiles.length > 0 && Ctrl.apiReachable
                        onClicked: Ctrl.sendViaQuickShareQr()
                    }
                    FinnButton {
                        text: "Weboberfläche"
                        variant: "ghost"
                        onClicked: Ctrl.openWebUi()
                    }
                }

                // Pairing panel
                FinnGlassPanel {
                    visible: win.pairingOpen
                    width: parent.width
                    height: pairCol.implicitHeight + 28
                    radius: FinnTheme.radiusLg
                    Column {
                        id: pairCol
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 8
                        Row {
                            width: parent.width
                            Text {
                                text: "Internet-P2P koppeln (Wireweave)"
                                color: FinnTheme.ink
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 14
                                font.weight: Font.Medium
                                width: Math.max(0, parent.width - pairClose.width)
                            }
                            FinnIconButton {
                                id: pairClose
                                iconName: "x"
                                buttonSize: 24
                                iconSize: 13
                                tooltipText: "Schließen"
                                onClicked: { win.pairingOpen = false; Ctrl.cancelWirePairing() }
                            }
                        }
                        Text {
                            width: parent.width
                            text: "Beide Geräte müssen dieselbe FinnShare-Version verwenden. Der Code ist kurz gültig; die andere Seite muss die Kopplung bestätigen."
                            color: FinnTheme.mute
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                        }
                        Row {
                            visible: Ctrl.pairingRequestName.length > 0
                            spacing: 8
                            Text {
                                text: Ctrl.pairingRequestName + " möchte koppeln"
                                color: FinnTheme.ink
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 12
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            FinnButton { text: "Annehmen"; variant: "primary"; onClicked: Ctrl.answerWirePairing(true) }
                            FinnButton { text: "Ablehnen"; variant: "ghost"; onClicked: Ctrl.answerWirePairing(false) }
                        }
                        Row {
                            visible: Ctrl.pairingActive && Ctrl.pairingCode.length > 0
                            spacing: 12
                            Image {
                                visible: Ctrl.pairingQr.length > 0
                                source: Ctrl.pairingQr
                                width: 110
                                height: 110
                                sourceSize.width: 220
                                sourceSize.height: 220
                                fillMode: Image.PreserveAspectFit
                            }
                            Column {
                                spacing: 5
                                anchors.verticalCenter: parent.verticalCenter
                                Text {
                                    text: Ctrl.pairingCode.length > 0
                                        ? Ctrl.pairingCode.substring(0, 3) + " " + Ctrl.pairingCode.substring(3)
                                        : ""
                                    color: FinnTheme.ink
                                    font.family: "monospace"
                                    font.pixelSize: 28
                                    font.weight: Font.Medium
                                }
                                Text {
                                    width: 280
                                    text: Ctrl.pairingStatus
                                    color: FinnTheme.mute
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 11
                                    wrapMode: Text.Wrap
                                }
                            }
                        }
                        Row {
                            spacing: 8
                            Text {
                                text: "Code eines anderen Geräts"
                                color: FinnTheme.mute
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 12
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Rectangle {
                                width: 120
                                height: 28
                                radius: FinnTheme.radiusSm
                                color: FinnTheme.surfaceInput
                                border.color: FinnTheme.hair
                                border.width: 0.5
                                TextInput {
                                    id: joinInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    maximumLength: 6
                                    color: FinnTheme.ink
                                    font.family: "monospace"
                                    font.pixelSize: 14
                                    onTextChanged: win.joinCode = text
                                    onAccepted: Ctrl.joinWirePairing(win.joinCode)
                                }
                            }
                            FinnButton {
                                text: "Verbinden"
                                enabled: win.joinCode.length === 6
                                onClicked: Ctrl.joinWirePairing(win.joinCode)
                            }
                            FinnButton {
                                text: "Eigenen Code erzeugen"
                                variant: "ghost"
                                onClicked: Ctrl.startWirePairing()
                            }
                        }
                        Text {
                            visible: Ctrl.pairingStatus.length > 0 && !(Ctrl.pairingActive && Ctrl.pairingCode.length > 0)
                            width: parent.width
                            text: Ctrl.pairingStatus
                            color: FinnTheme.mute
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                        }
                    }
                }

                // Browser share QR panel
                FinnGlassPanel {
                    visible: (Ctrl.browserShare.url || "").length > 0
                    width: parent.width
                    height: browserCol.implicitHeight + 28
                    radius: FinnTheme.radiusLg
                    Column {
                        id: browserCol
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 6
                        Row {
                            width: parent.width
                            Text {
                                text: "Browser-Download (QR/PIN)"
                                color: FinnTheme.ink
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 14
                                font.weight: Font.Medium
                                width: Math.max(0, parent.width - stopShareBtn.width)
                            }
                            FinnButton {
                                id: stopShareBtn
                                text: "Beenden"
                                variant: "ghost"
                                onClicked: Ctrl.stopBrowserShare()
                            }
                        }
                        Text {
                            width: parent.width
                            text: "Link: " + (Ctrl.browserShare.url || "")
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                        }
                        Text {
                            visible: (Ctrl.browserShare.pin || "").length > 0
                            text: "PIN: " + (Ctrl.browserShare.pin || "")
                            color: FinnTheme.ink
                            font.family: "monospace"
                            font.pixelSize: 18
                            font.weight: Font.Medium
                        }
                        Text {
                            width: parent.width
                            text: "Der Link ist nur für dieses Zeitfenster gültig. Der Browser lädt die Dateien direkt von diesem Gerät."
                            color: FinnTheme.mute
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                        }
                    }
                }

                // Quick Share QR fallback (Samsung/Android camera scan)
                FinnGlassPanel {
                    visible: Ctrl.qrSendActive
                    width: parent.width
                    height: qrSendCol.implicitHeight + 28
                    radius: FinnTheme.radiusLg
                    Column {
                        id: qrSendCol
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 8
                        Row {
                            width: parent.width
                            Text {
                                width: Math.max(0, parent.width - qrCancelBtn.width)
                                text: "Quick Share per QR-Code"
                                color: FinnTheme.ink
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 14
                                font.weight: Font.Medium
                            }
                            FinnButton {
                                id: qrCancelBtn
                                text: "Abbrechen"
                                variant: "ghost"
                                onClicked: Ctrl.cancelQuickShareQr()
                            }
                        }
                        Image {
                            visible: Ctrl.qrSendImage.length > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 160
                            height: 160
                            source: Ctrl.qrSendImage
                            sourceSize.width: 320
                            sourceSize.height: 320
                            cache: false
                            fillMode: Image.PreserveAspectFit
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: "Mit der Kamera des Android- oder Samsung-Geräts scannen. Der Code ist nur kurz gültig."
                            color: FinnTheme.mute
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                        }
                    }
                }

                Item { width: 1; height: 8 }
            }
        }

        // ---- AirPlay mode ------------------------------------------------
        Flickable {
            visible: Ctrl.mode === "airplay"
            anchors.fill: parent
            clip: true
            contentHeight: airCol.implicitHeight + 8
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: airCol
                width: parent.width
                spacing: 10

                Row {
                    width: parent.width
                    spacing: 8
                    FinnButton {
                        text: "Empfänger suchen"
                        iconName: "search-01"
                        enabled: !Ctrl.airPlayBusy
                        onClicked: Ctrl.refreshAirPlay()
                    }
                    FinnBadge {
                        text: Ctrl.airPlayMirrorAvailable ? "doubletake verfügbar" : "doubletake nicht installiert"
                        tone: Ctrl.airPlayMirrorAvailable ? "success" : "warning"
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    FinnBadge {
                        text: Ctrl.airPlayRaopAvailable ? "PipeWire RAOP verfügbar" : "RAOP nicht verfügbar"
                        tone: Ctrl.airPlayRaopAvailable ? "success" : "warning"
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Text {
                    visible: Ctrl.airPlayError.length > 0
                    width: parent.width
                    text: Ctrl.airPlayError
                    color: FinnTheme.warning
                    font.family: FinnTheme.fontFamily
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }

                FinnGlassPanel {
                    width: parent.width
                    height: senderCol.implicitHeight + 28
                    radius: FinnTheme.radiusLg
                    Column {
                        id: senderCol
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 8
                        Text {
                            text: "An AirPlay-Geräte senden"
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 15
                            font.weight: Font.Medium
                        }
                        Text {
                            width: parent.width
                            text: "Bildschirmspiegelung erfolgt über doubletake als separaten Prozess (Beta). Audio nutzt PipeWire RAOP und ist ein experimenteller Fallback."
                            color: FinnTheme.mute
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                        }
                        Text {
                            width: parent.width
                            text: "Gefundene AirPlay-Empfänger (mDNS)"
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        Text {
                            visible: Ctrl.airPlayReceivers.length === 0
                            width: parent.width
                            text: "Keine Empfänger gefunden. Apple TV oder AirPlay-Lautsprecher müssen im selben Netzwerk sichtbar sein."
                            color: FinnTheme.mute
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                        }
                        Repeater {
                            model: Ctrl.airPlayReceivers
                            delegate: Row {
                                width: senderCol.width
                                spacing: 8
                                Column {
                                    width: Math.max(0, parent.width - mirrorBtn.width - 12)
                                    Text {
                                        text: modelData.name
                                        color: FinnTheme.ink
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        width: parent.width
                                    }
                                    Text {
                                        text: (modelData.ip || "") + " · "
                                            + ((modelData.screen === true) ? "Bildschirm" : (modelData.screen === false ? "kein Bildschirm" : "Bildschirm unbekannt"))
                                        color: FinnTheme.mute
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 10
                                    }
                                }
                                FinnButton {
                                    id: mirrorBtn
                                    text: "Bildschirm spiegeln"
                                    enabled: Ctrl.airPlayMirrorAvailable && !Ctrl.airPlayBusy
                                        && (modelData.ip || "").length > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    onClicked: Ctrl.airPlayMirrorConnect(modelData.ip, 0, "")
                                }
                            }
                        }
                        Text {
                            visible: !Ctrl.airPlayMirrorAvailable
                            width: parent.width
                            text: "Bildschirmspiegelung ist nicht verfügbar: doubletake ist nicht installiert. Es werden keine nicht unterstützten Optionen angeboten."
                            color: FinnTheme.warning
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                        }
                        Text {
                            visible: Ctrl.airPlayStreams.length > 0
                            text: "Aktive Spiegelungen"
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        Repeater {
                            model: Ctrl.airPlayStreams
                            delegate: Row {
                                width: senderCol.width
                                spacing: 8
                                Text {
                                    width: Math.max(0, parent.width - stopStream.width - 12)
                                    text: (modelData.device || modelData.device_ip || "") + " · " + (modelData.state || "")
                                    color: FinnTheme.ink
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                FinnButton {
                                    id: stopStream
                                    text: "Beenden"
                                    onClicked: Ctrl.airPlayMirrorDisconnect(modelData.device_ip || "")
                                }
                            }
                        }
                        Text {
                            visible: Ctrl.airPlayMirrorDevices.length > 0
                            text: "doubletake-Empfänger"
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        Repeater {
                            model: Ctrl.airPlayMirrorDevices
                            delegate: Row {
                                width: senderCol.width
                                spacing: 8
                                Text {
                                    width: Math.max(0, parent.width - connectBtn.width - 12)
                                    text: modelData.name + " (" + modelData.ip + ")"
                                    color: FinnTheme.ink
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                FinnButton {
                                    id: connectBtn
                                    text: "Spiegeln"
                                    variant: "primary"
                                    enabled: Ctrl.airPlayMirrorAvailable && !Ctrl.airPlayBusy
                                    onClicked: Ctrl.airPlayMirrorConnect(modelData.ip, modelData.port || 0, "")
                                }
                            }
                        }

                        FinnDivider { width: parent.width }

                        Text {
                            text: "Audioausgabe (PipeWire RAOP)"
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        Text {
                            visible: !Ctrl.airPlayRaopAvailable
                            width: parent.width
                            text: "PipeWire RAOP ist auf diesem System nicht verfügbar."
                            color: FinnTheme.warning
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                        }
                        Text {
                            visible: Ctrl.airPlayRaopAvailable && Ctrl.airPlaySpeakers.length === 0
                            width: parent.width
                            text: "Keine AirPlay-Lautsprecher als PipeWire-Sink gefunden. Empfänger im Netzwerk einschalten und erneut suchen."
                            color: FinnTheme.mute
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                        }
                        Repeater {
                            model: Ctrl.airPlaySpeakers
                            delegate: Row {
                                width: senderCol.width
                                spacing: 8
                                Text {
                                    width: Math.max(0, parent.width - playBtn.width - 12)
                                    text: modelData.name
                                    color: FinnTheme.ink
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                FinnButton {
                                    id: playBtn
                                    text: "Audio hierhin"
                                    enabled: Ctrl.airPlayRaopAvailable && !Ctrl.airPlayBusy
                                    onClicked: Ctrl.airPlaySpeakersPlay(modelData.id)
                                }
                            }
                        }
                        FinnButton {
                            visible: Ctrl.airPlayRaopAvailable
                            text: "Audio zurück auf diesen PC"
                            variant: "ghost"
                            enabled: !Ctrl.airPlayBusy
                            onClicked: Ctrl.airPlaySpeakersPc()
                        }
                    }
                }

                FinnGlassPanel {
                    width: parent.width
                    height: receiverCol.implicitHeight + 28
                    radius: FinnTheme.radiusLg
                    Column {
                        id: receiverCol
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 8
                        Text {
                            text: "AirPlay auf FinnOS empfangen"
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 15
                            font.weight: Font.Medium
                        }
                        Row {
                            width: parent.width
                            spacing: 8
                            Column {
                                width: Math.max(0, parent.width - startMirrorBtn.width - 12)
                                Text {
                                    text: "Bildschirm und Audio (UxPlay, Beta)"
                                    color: FinnTheme.ink
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 12
                                }
                                Text {
                                    text: Ctrl.airPlayReceiverMirrorAvailable ? "UxPlay ist installiert" : "UxPlay ist nicht installiert"
                                    color: Ctrl.airPlayReceiverMirrorAvailable ? FinnTheme.mute : FinnTheme.warning
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 11
                                }
                            }
                            FinnButton {
                                id: startMirrorBtn
                                text: "Starten"
                                enabled: Ctrl.airPlayReceiverMirrorAvailable
                                    && Ctrl.airPlayReceiverActive.length === 0 && !Ctrl.airPlayBusy
                                onClicked: Ctrl.airPlayReceiverStart("mirror")
                            }
                        }
                        Row {
                            width: parent.width
                            spacing: 8
                            Column {
                                width: Math.max(0, parent.width - startAudioBtn.width - 12)
                                Text {
                                    text: "Nur Audio (Shairport Sync, Beta)"
                                    color: FinnTheme.ink
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 12
                                }
                                Text {
                                    text: Ctrl.airPlayReceiverAudioAvailable ? "Shairport Sync ist installiert" : "Shairport Sync ist nicht installiert"
                                    color: Ctrl.airPlayReceiverAudioAvailable ? FinnTheme.mute : FinnTheme.warning
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 11
                                }
                            }
                            FinnButton {
                                id: startAudioBtn
                                text: "Starten"
                                enabled: Ctrl.airPlayReceiverAudioAvailable
                                    && Ctrl.airPlayReceiverActive.length === 0 && !Ctrl.airPlayBusy
                                onClicked: Ctrl.airPlayReceiverStart("audio")
                            }
                        }
                        Row {
                            width: parent.width
                            spacing: 8
                            Text {
                                width: Math.max(0, parent.width - stopReceiverBtn.width - 12)
                                text: Ctrl.airPlayReceiverActive.length === 0
                                    ? "Kein Empfänger aktiv"
                                    : ("Aktiv: " + (Ctrl.airPlayReceiverActive === "mirror" ? "Bildschirm und Audio" : "Audio"))
                                color: FinnTheme.mute
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 11
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            FinnButton {
                                id: stopReceiverBtn
                                text: "Stoppen"
                                enabled: Ctrl.airPlayReceiverActive.length > 0 && !Ctrl.airPlayBusy
                                onClicked: Ctrl.airPlayReceiverStop()
                            }
                        }
                    }
                }
                Item { width: 1; height: 8 }
            }
        }

        // ---- Relay confirmation overlay ---------------------------------
        Rectangle {
            visible: Ctrl.relayPromptVisible
            anchors.fill: parent
            color: FinnTheme.withAlpha("#000000", 0.28)
            MouseArea { anchors.fill: parent }
            FinnGlassPanel {
                anchors.centerIn: parent
                width: Math.min(520, parent.width - 48)
                height: relayCol.implicitHeight + 32
                radius: FinnTheme.radiusLg
                Column {
                    id: relayCol
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 10
                    Text {
                        text: "Über Relay senden?"
                        color: FinnTheme.ink
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 16
                        font.weight: Font.Medium
                    }
                    Text {
                        width: parent.width
                        text: "Dieses Gerät ist gerade nicht direkt erreichbar. Die Übertragung kann stattdessen verschlüsselt über öffentliche Relays laufen. Das ist langsamer; die Relays können Zeitpunkt und Datenmenge erkennen, nicht aber den Dateiinhalt. Trotzdem fortfahren?"
                        color: FinnTheme.ink
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                        lineHeight: 17
                        lineHeightMode: Text.FixedHeight
                    }
                    Text {
                        text: (Ctrl.relayPrompt.name || "") + " · " + (Ctrl.relayPrompt.files || 0)
                            + " Datei(en), " + (Ctrl.relayPrompt.totalSize || "")
                        color: FinnTheme.mute
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 11
                    }
                    Row {
                        anchors.right: parent.right
                        spacing: 8
                        FinnButton {
                            text: "Abbrechen"
                            onClicked: Ctrl.cancelRelaySend()
                        }
                        FinnButton {
                            text: "Über Relay senden"
                            variant: "primary"
                            onClicked: Ctrl.confirmRelaySend()
                        }
                    }
                }
            }
        }

        // ---- Background notice -----------------------------------------
        FinnGlassPanel {
            visible: Ctrl.backgroundNotice
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.margins: 12
            width: Math.min(360, parent.width - 24)
            height: 44
            radius: FinnTheme.radiusMd
            Text {
                anchors.fill: parent
                anchors.margins: 10
                verticalAlignment: Text.AlignVCenter
                text: "Übertragungen laufen weiter im Hintergrund."
                color: FinnTheme.ink
                font.family: FinnTheme.fontFamily
                font.pixelSize: 12
            }
        }
    }

    // ---- Incoming offer window (independent from the main window) -----
    Window {
        id: offerWindow
        width: 460
        height: Math.min(620, offerCol.implicitHeight + 40)
        visible: Ctrl.offers.length > 0
        transientParent: null
        flags: Qt.Window | Qt.FramelessWindowHint
        color: "transparent"
        title: "FinnShare – Eingehendes Angebot"

        readonly property var offer: Ctrl.offers.length > 0 ? Ctrl.offers[0] : null

        onVisibleChanged: {
            if (visible && offer && offer.id !== win.lastOfferId) {
                win.offerSelection = ({})
                win.lastOfferId = offer.id
            }
        }

        Connections {
            target: Ctrl
            function onChanged() {
                if (offerWindow.offer && offerWindow.offer.id !== win.lastOfferId) {
                    win.offerSelection = ({})
                    win.lastOfferId = offerWindow.offer.id
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            color: FinnTheme.withAlpha("#000000", 0.18)
            FinnGlassPanel {
                anchors.fill: parent
                anchors.margins: 8
                radius: FinnTheme.radiusLg
                Column {
                    id: offerCol
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8
                    Row {
                        width: parent.width
                        Text {
                            width: Math.max(0, parent.width - offerCount.width)
                            text: "Eingehendes Angebot"
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 16
                            font.weight: Font.Medium
                        }
                        FinnBadge {
                            id: offerCount
                            text: (Ctrl.offers.length > 1 ? (Ctrl.offers.length - 1) + " weitere" : "")
                            visible: Ctrl.offers.length > 1
                            tone: "neutral"
                        }
                    }
                    Text {
                        width: parent.width
                        text: offerWindow.offer
                            ? (offerWindow.offer.from + " · " + offerWindow.offer.protocolLabel
                               + (offerWindow.offer.via === "relay" ? " · über verschlüsselte Relays" : "")
                               + " · " + offerWindow.offer.totalSizeText)
                            : ""
                        color: FinnTheme.mute
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                    Flickable {
                        width: parent.width
                        height: Math.min(260, offerList.implicitHeight)
                        contentHeight: offerList.implicitHeight
                        clip: true
                        Column {
                            id: offerList
                            width: parent.width
                            spacing: 2
                            Repeater {
                                model: offerWindow.offer ? offerWindow.offer.files : []
                                delegate: Row {
                                    width: offerList.width
                                    height: 30
                                    spacing: 8
                                    FinnToggle {
                                        checked: win.offerSelection[modelData.id] !== false
                                        onToggled: (v) => win.toggleOfferFile(modelData.id, v)
                                    }
                                    Text {
                                        width: Math.max(0, parent.width - 54 - fsize.width)
                                        text: modelData.name
                                        color: FinnTheme.ink
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 12
                                        elide: Text.ElideMiddle
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        id: fsize
                                        text: modelData.sizeText
                                        color: FinnTheme.mute
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 11
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        width: parent.width
                        text: offerWindow.offer && offerWindow.offer.partialAllowed
                            ? "Sie können einzelne Dateien abwählen. Unbekannte Geräte werden nie automatisch angenommen."
                            : "Alle Dateien werden gemeinsam angenommen oder abgelehnt."
                        color: FinnTheme.mute
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                    }
                    Row {
                        anchors.right: parent.right
                        spacing: 8
                        FinnButton {
                            text: "Ablehnen"
                            variant: "ghost"
                            onClicked: {
                                if (offerWindow.offer) Ctrl.answerOffer(offerWindow.offer.id, false, [])
                            }
                        }
                        FinnButton {
                            text: "Annehmen"
                            variant: "primary"
                            onClicked: {
                                if (!offerWindow.offer) return
                                const ids = win.selectedOfferIds(offerWindow.offer)
                                if (ids.length === 0) return
                                Ctrl.answerOffer(offerWindow.offer.id, true, ids)
                            }
                        }
                    }
                }
            }
        }
    }
}
