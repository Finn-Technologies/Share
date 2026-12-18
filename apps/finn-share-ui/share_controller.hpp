// finn-share-ui: native FinnShare dialog.
// Visible UI in FinnUI; daemon API for LAN protocols; hidden WebEngine
// Wireweave transport for Internet P2P. GPL-3.0-or-later.

#pragma once

#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QObject>
#include <QSet>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

class WireTransport;
class QTimer;

class ShareController : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool apiReachable READ apiReachable NOTIFY changed)
    Q_PROPERTY(QString mode READ mode WRITE setMode NOTIFY changed)
    Q_PROPERTY(QString lastMessage READ lastMessage NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString aliasName READ aliasName NOTIFY changed)
    Q_PROPERTY(QString downloadDir READ downloadDir NOTIFY changed)
    Q_PROPERTY(bool internetP2pEnabled READ internetP2pEnabled NOTIFY changed)
    Q_PROPERTY(QString relayFallback READ relayFallback NOTIFY changed)
    Q_PROPERTY(QVariantList selectedFiles READ selectedFiles NOTIFY changed)
    Q_PROPERTY(qint64 selectedBytes READ selectedBytes NOTIFY changed)
    Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)
    Q_PROPERTY(QString selectedDeviceKey READ selectedDeviceKey NOTIFY changed)
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY changed)
    Q_PROPERTY(QVariantList offers READ offers NOTIFY changed)
    Q_PROPERTY(bool activeTransfers READ activeTransfers NOTIFY changed)
    Q_PROPERTY(bool relayPromptVisible READ relayPromptVisible NOTIFY changed)
    Q_PROPERTY(QVariantMap relayPrompt READ relayPrompt NOTIFY changed)
    Q_PROPERTY(bool wireReady READ wireReady NOTIFY changed)
    Q_PROPERTY(bool wireAvailable READ wireAvailable NOTIFY changed)
    Q_PROPERTY(bool wireConnected READ wireConnected NOTIFY changed)
    Q_PROPERTY(QString wireError READ wireError NOTIFY changed)
    Q_PROPERTY(int wirePeers READ wirePeers NOTIFY changed)
    Q_PROPERTY(QString wireNetwork READ wireNetwork NOTIFY changed)
    Q_PROPERTY(bool pairingActive READ pairingActive NOTIFY changed)
    Q_PROPERTY(QString pairingCode READ pairingCode NOTIFY changed)
    Q_PROPERTY(QString pairingRole READ pairingRole NOTIFY changed)
    Q_PROPERTY(QString pairingStatus READ pairingStatus NOTIFY changed)
    Q_PROPERTY(QString pairingRequestName READ pairingRequestName NOTIFY changed)
    Q_PROPERTY(QString pairingQr READ pairingQr NOTIFY changed)
    Q_PROPERTY(bool airPlayAvailable READ airPlayAvailable NOTIFY changed)
    Q_PROPERTY(bool airPlayMirrorAvailable READ airPlayMirrorAvailable NOTIFY changed)
    Q_PROPERTY(bool airPlayRaopAvailable READ airPlayRaopAvailable NOTIFY changed)
    Q_PROPERTY(bool airPlayReceiverMirrorAvailable READ airPlayReceiverMirrorAvailable NOTIFY changed)
    Q_PROPERTY(bool airPlayReceiverAudioAvailable READ airPlayReceiverAudioAvailable NOTIFY changed)
    Q_PROPERTY(QString airPlayReceiverActive READ airPlayReceiverActive NOTIFY changed)
    Q_PROPERTY(QVariantList airPlayReceivers READ airPlayReceivers NOTIFY changed)
    Q_PROPERTY(QVariantList airPlayMirrorDevices READ airPlayMirrorDevices NOTIFY changed)
    Q_PROPERTY(QVariantList airPlayStreams READ airPlayStreams NOTIFY changed)
    Q_PROPERTY(QVariantList airPlaySpeakers READ airPlaySpeakers NOTIFY changed)
    Q_PROPERTY(QString airPlayDefaultSpeaker READ airPlayDefaultSpeaker NOTIFY changed)
    Q_PROPERTY(QString airPlayError READ airPlayError NOTIFY changed)
    Q_PROPERTY(bool airPlayBusy READ airPlayBusy NOTIFY changed)
    Q_PROPERTY(bool backgroundNotice READ backgroundNotice NOTIFY changed)
    Q_PROPERTY(QVariantMap browserShare READ browserShare NOTIFY changed)
    Q_PROPERTY(bool qrSendActive READ qrSendActive NOTIFY changed)
    Q_PROPERTY(QString qrSendImage READ qrSendImage NOTIFY changed)
    Q_PROPERTY(QString startAction READ startAction WRITE setStartAction NOTIFY changed)
    Q_PROPERTY(bool offerOnly READ offerOnly NOTIFY offerOnlyChanged)
    Q_PROPERTY(bool offersLoaded READ offersLoaded NOTIFY changed)

public:
    explicit ShareController(QObject* parent = nullptr);
    ~ShareController() override;

    void setInitialPaths(const QStringList& paths);

    bool apiReachable() const { return m_apiReachable; }
    QString mode() const { return m_mode; }
    void setMode(const QString& mode);
    QString lastMessage() const { return m_lastMessage; }
    bool busy() const { return m_busy; }
    QString aliasName() const { return m_alias; }
    QString downloadDir() const { return m_downloadDir; }
    bool internetP2pEnabled() const { return m_internetP2p; }
    QString relayFallback() const { return m_relayFallback; }
    QVariantList selectedFiles() const { return m_files; }
    qint64 selectedBytes() const { return m_selectedBytes; }
    QVariantList devices() const { return m_devices; }
    QString selectedDeviceKey() const { return m_selectedDeviceKey; }
    QVariantList jobs() const { return m_jobs; }
    QVariantList offers() const { return m_offers; }
    bool activeTransfers() const;
    bool relayPromptVisible() const { return m_relayPromptVisible; }
    QVariantMap relayPrompt() const { return m_relayPrompt; }
    bool wireReady() const { return m_wireReady; }
    bool wireAvailable() const { return m_wireAvailable; }
    bool wireConnected() const { return m_wireConnected; }
    QString wireError() const { return m_wireError; }
    int wirePeers() const { return m_wirePeers; }
    QString wireNetwork() const { return m_wireNetwork; }
    bool pairingActive() const { return m_pairingActive; }
    QString pairingCode() const { return m_pairingCode; }
    QString pairingRole() const { return m_pairingRole; }
    QString pairingStatus() const { return m_pairingStatus; }
    QString pairingRequestName() const { return m_pairingRequestName; }
    QString pairingQr() const { return m_pairingQr; }
    bool airPlayAvailable() const { return m_airPlayMirror || m_airPlayRaop || m_airPlayReceiverMirror || m_airPlayReceiverAudio; }
    bool airPlayMirrorAvailable() const { return m_airPlayMirror; }
    bool airPlayRaopAvailable() const { return m_airPlayRaop; }
    bool airPlayReceiverMirrorAvailable() const { return m_airPlayReceiverMirror; }
    bool airPlayReceiverAudioAvailable() const { return m_airPlayReceiverAudio; }
    QString airPlayReceiverActive() const { return m_airPlayReceiverActive; }
    QVariantList airPlayReceivers() const { return m_airPlayReceivers; }
    QVariantList airPlayMirrorDevices() const { return m_airPlayMirrorDevices; }
    QVariantList airPlayStreams() const { return m_airPlayStreams; }
    QVariantList airPlaySpeakers() const { return m_airPlaySpeakers; }
    QString airPlayDefaultSpeaker() const { return m_airPlayDefaultSpeaker; }
    QString airPlayError() const { return m_airPlayError; }
    bool airPlayBusy() const { return m_airPlayBusy; }
    bool backgroundNotice() const { return m_backgroundNotice; }
    QVariantMap browserShare() const { return m_browserShare; }
    bool qrSendActive() const { return m_qrSendActive; }
    QString qrSendImage() const { return m_qrSendImage; }
    QString startAction() const { return m_startAction; }
    void setStartAction(const QString& value) { if (m_startAction == value) return; m_startAction = value; emit changed(); }
    bool offerOnly() const { return m_offerOnly; }
    bool offersLoaded() const { return m_offersLoaded; }
    void setOfferOnly(bool value);

    Q_INVOKABLE void start();
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void refreshDevices(bool discoverNow = true);
    Q_INVOKABLE void pickFiles();
    Q_INVOKABLE void pickFolder();
    Q_INVOKABLE void addPaths(const QVariantList& paths);
    Q_INVOKABLE void removeFile(int index);
    Q_INVOKABLE void clearFiles();
    Q_INVOKABLE void selectDevice(const QString& key);
    Q_INVOKABLE void requestSend(const QString& key);
    Q_INVOKABLE void confirmRelaySend();
    Q_INVOKABLE void cancelRelaySend();
    Q_INVOKABLE void cancelJob(const QString& id);
    Q_INVOKABLE void answerOffer(const QString& id, bool accept, const QVariantList& fileIds);
    Q_INVOKABLE void startWirePairing();
    Q_INVOKABLE void joinWirePairing(const QString& code);
    Q_INVOKABLE void answerWirePairing(bool accept);
    Q_INVOKABLE void cancelWirePairing();
    Q_INVOKABLE void revokePaired(const QString& pubkey);
    Q_INVOKABLE void refreshAirPlay();
    Q_INVOKABLE void airPlayMirrorConnect(const QString& ip, int port, const QString& pin);
    Q_INVOKABLE void airPlayMirrorDisconnect(const QString& ip);
    Q_INVOKABLE void airPlaySpeakersPlay(int id);
    Q_INVOKABLE void airPlaySpeakersPc();
    Q_INVOKABLE void airPlayReceiverStart(const QString& profile);
    Q_INVOKABLE void airPlayReceiverStop();
    Q_INVOKABLE void shareViaBrowser();
    Q_INVOKABLE void stopBrowserShare();
    Q_INVOKABLE void sendViaQuickShareQr();
    Q_INVOKABLE void cancelQuickShareQr();
    Q_INVOKABLE void openWebUi();
    Q_INVOKABLE void openSettings();
    Q_INVOKABLE void setBackgroundNotice(bool shown);
    void activateFromExternal(const QString& mode, const QStringList& paths);

private slots:
    void onPortalPickerResponse(uint response, const QVariantMap& results);

signals:
    void changed();
    void offerOnlyChanged();
    void activationRequested(QString mode, QStringList paths);
    void toast(const QString& message, const QString& severity);
    void closeAfterBackgroundWork();

private:
    using ApiDone = std::function<void(bool ok, int code, const QByteArray& body, const QByteArray& err)>;

    void api(const QString& method, const QString& path, const QJsonObject& body, ApiDone done,
             int timeoutMs = 8000);
    void setMessage(const QString& message, const QString& severity = QStringLiteral("info"));
    void updateSettings(const QJsonObject& settings);
    void updateDevicesFromDaemon(const QJsonArray& devices);
    void rebuildDevices();
    void rebuildOffers();
    void rebuildJobs();
    void updateFiles();
    void ensureWireTransport();
    void stopWireTransport();
    void writeWireStatus();
    void handleWireEvent(const QJsonObject& event);
    void handleWireState(const QJsonObject& event);
    void syncPairedFromDaemon();
    void persistPaired(const QString& pubkey, const QString& name);
    void sendToWire(const QString& key, const QString& via);
    void sendToLan(const QVariantMap& device);
    void answerWireOffer(const QString& id, bool accept, const QVariantList& fileIds);
    void processHistory(const QJsonArray& events);
    void pollFast();
    void pollSlow();
    void refreshAirPlayStatus(bool fromScan = false);
    void setAirPlayError(const QString& error);

    WireTransport* m_wire = nullptr;
    QTimer* m_fastTimer = nullptr;
    QTimer* m_slowTimer = nullptr;
    QTimer* m_airPlayTimer = nullptr;

    bool m_started = false;
    bool m_apiReachable = false;
    bool m_busy = false;
    bool m_discovering = false;
    bool m_offersInFlight = false;
    bool m_jobsInFlight = false;
    bool m_historyInFlight = false;
    bool m_settingsInFlight = false;
    bool m_statusInFlight = false;
    bool m_pairedInFlight = false;
    QString m_mode = QStringLiteral("share");
    QString m_lastMessage;
    QString m_alias = QStringLiteral("FinnOS");
    QString m_downloadDir;
    QString m_stateDir;
    bool m_internetP2p = true;
    QString m_relayFallback = QStringLiteral("ask");
    bool m_autoAcceptPaired = false;
    QString m_selectedDeviceKey;
    QVariantList m_files;
    qint64 m_selectedBytes = 0;
    QVariantList m_lanDevices;
    QVariantList m_wireDevices;
    QVariantList m_devices;
    QVariantList m_jobs;
    QVariantList m_offers;
    QHash<QString, QVariantMap> m_daemonJobs;
    QHash<QString, QVariantMap> m_wireJobs;
    QHash<QString, QVariantMap> m_progress; // job id -> done/size
    QHash<QString, QVariantMap> m_daemonOffers;
    QHash<QString, QVariantMap> m_wireOffers;
    QJsonArray m_pairedDevices;
    bool m_pairedLoaded = false;
    bool m_migrateWireMembers = true;
    bool m_pairJustHappened = false;
    bool m_historyInitialized = false;
    bool m_portalPickerActive = false;
    bool m_portalPickerFolder = false;
    QString m_portalPickerPath;
    int m_historySeq = -1;
    bool m_relayPromptVisible = false;
    QVariantMap m_relayPrompt;
    bool m_wireReady = false;
    bool m_wireAvailable = false;
    bool m_wireConnected = false;
    QString m_wireError;
    int m_wirePeers = 0;
    int m_wireRelayTotal = 0;
    int m_wireRelayConnected = 0;
    QString m_wireNetwork = QStringLiteral("checking");
    bool m_pairingActive = false;
    QString m_pairingCode;
    QString m_pairingRole;
    QString m_pairingStatus;
    QString m_pairingRequestName;
    QString m_pairingQr;
    bool m_airPlayMirror = false;
    bool m_airPlayRaop = false;
    bool m_airPlayReceiverMirror = false;
    bool m_airPlayReceiverAudio = false;
    QString m_airPlayReceiverActive;
    QVariantList m_airPlayReceivers;
    QVariantList m_airPlayMirrorDevices;
    QVariantList m_airPlayStreams;
    QVariantList m_airPlaySpeakers;
    QString m_airPlayDefaultSpeaker;
    QString m_airPlayError;
    bool m_airPlayBusy = false;
    bool m_airPlayScanning = false;
    bool m_backgroundNotice = false;
    QVariantMap m_browserShare;
    bool m_qrSendActive = false;
    QString m_qrSendImage;
    QString m_qrSendJob;
    bool m_offerOnly = false;
    QString m_startAction;
    bool m_offersLoaded = false;
};
