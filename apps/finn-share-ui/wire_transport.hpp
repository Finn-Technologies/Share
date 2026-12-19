// Hidden Qt WebEngine transport for Wireweave Internet P2P.
// Strict QWebChannel contract: status events, bounded chunk reads from the
// files the native UI chose, chunked .part writes into the download folder,
// pairing and relay-consent commands. JavaScript never receives local paths.

#pragma once

#include <QCryptographicHash>
#include <QFile>
#include <QHash>
#include <QJsonObject>
#include <QObject>
#include <QQueue>
#include <QSharedPointer>
#include <QVariantList>
#include <QVariantMap>

class QWebChannel;
class QWebEngineView;
class QWebEnginePage;

class WireTransport : public QObject {
    Q_OBJECT

public:
    explicit WireTransport(QObject* parent = nullptr);
    ~WireTransport() override;

    void start(const QString& alias, const QVariantList& files, const QString& downloadDir,
               const QString& stateDir);
    void setShareFiles(const QVariantList& files);
    void setAlias(const QString& alias);
    void sendFiles(const QString& pubkey, const QString& label, const QString& via,
                   const QJsonArray& files);
    void answerOffer(const QString& id, bool accept, const QStringList& fileIds);
    void cancel(const QString& id);
    void openPairing(const QString& code, const QString& role);
    void answerPair(bool accept);
    void closePairing();
    void leaveZone();
    void revokeMember(const QString& pubkey);
    void requestQr(const QString& text);
    bool isReady() const { return m_ready; }
    bool isAvailable() const { return m_view != nullptr; }

    // QWebChannel bridge methods (called from the hidden page).
    Q_INVOKABLE void event(const QString& json);
    Q_INVOKABLE QString storageGet(const QString& key);
    Q_INVOKABLE void saveStorage(const QString& key, const QString& value);
    Q_INVOKABLE QString readFileChunk(const QString& id, double offset, int length);
    Q_INVOKABLE bool receiveNameExists(const QString& name) const;
    Q_INVOKABLE QString beginReceiveFile(const QString& name);
    Q_INVOKABLE bool writeReceiveChunk(const QString& id, const QString& base64);
    Q_INVOKABLE QString closeReceiveFile(const QString& id);
    Q_INVOKABLE void abortReceiveFile(const QString& id);

signals:
    void eventReceived(const QJsonObject& event);
    void fileSaved(const QString& name, qint64 size, const QString& sha256);
    void qrReady(const QString& dataUrl);
    void transportFailed(const QString& error);

private:
    struct ShareFile {
        QString path;
        QString name;
        qint64 size = 0;
        bool isDir = false;
    };
    struct ReceiveFile {
        QString id;
        QString partPath;
        QString dir;
        QString requestedName;
        QSharedPointer<QFile> file;
        QCryptographicHash hash{QCryptographicHash::Sha256};
        qint64 size = 0;
        bool failed = false;
        QString error;
    };

    void ensureView();
    void runJs(const QString& script);
    void flushQueue();
    void loadStorage();
    void saveStorageNow();
    QString uniqueFinalPath(const QString& dir, const QString& wantedName,
                            const QString& ignorePart = QString()) const;
    QString cleanReceiveName(const QString& raw) const;
    void writeStatusState();

    QWebEngineView* m_view = nullptr;
    QWebEnginePage* m_page = nullptr;
    QWebChannel* m_channel = nullptr;
    bool m_ready = false;
    bool m_loading = false;
    QQueue<QString> m_pending;
    QHash<QString, ShareFile> m_files;
    QHash<QString, QSharedPointer<ReceiveFile>> m_receiving;
    QHash<QString, QString> m_storage;
    QString m_downloadDir;
    QString m_stateDir;
    QString m_alias;
    int m_nextFileId = 1;
    int m_nextReceiveId = 1;
};
