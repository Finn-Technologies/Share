#include "wire_transport.hpp"

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QWebChannel>
#include <QWebEnginePage>
#include <QWebEngineProfile>
#include <QWebEngineSettings>
#include <QWebEngineView>

#include <algorithm>

namespace {
constexpr int kMaxChunk = 256 * 1024;
constexpr qint64 kMaxStorageValue = 64 * 1024;

QString jsonString(const QString& value) {
    QJsonArray array;
    array.append(value);
    return QString::fromUtf8(QJsonDocument(array).toJson(QJsonDocument::Compact))
        .mid(1).chopped(1);
}
}  // namespace

class TransportPage final : public QWebEnginePage {
public:
    using QWebEnginePage::QWebEnginePage;

protected:
    bool acceptNavigationRequest(const QUrl& url, NavigationType type, bool isMainFrame) override {
        if (type == QWebEnginePage::NavigationTypeLinkClicked) return false;
        if (!isMainFrame) return true;
        const QString scheme = url.scheme();
        return scheme == QLatin1String("qrc") || scheme == QLatin1String("data");
    }
};

WireTransport::WireTransport(QObject* parent) : QObject(parent) {}

WireTransport::~WireTransport() {
    if (m_view) {
        m_view->page()->deleteLater();
        m_view->deleteLater();
    }
}

void WireTransport::ensureView() {
    if (m_view) return;
    auto* profile = new QWebEngineProfile(this);
    profile->setPersistentStoragePath(
        QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + QStringLiteral("/wireweb"));
    profile->setCachePath(
        QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/wireweb"));
    profile->setPersistentCookiesPolicy(QWebEngineProfile::NoPersistentCookies);
    profile->setHttpCacheType(QWebEngineProfile::MemoryHttpCache);
    m_page = new TransportPage(profile, this);
    auto* settings = m_page->settings();
    settings->setAttribute(QWebEngineSettings::LocalContentCanAccessRemoteUrls, true);
    settings->setAttribute(QWebEngineSettings::LocalStorageEnabled, true);
    settings->setAttribute(QWebEngineSettings::JavascriptCanOpenWindows, false);
    settings->setAttribute(QWebEngineSettings::JavascriptCanAccessClipboard, false);
    settings->setAttribute(QWebEngineSettings::AllowRunningInsecureContent, false);
    settings->setAttribute(QWebEngineSettings::PlaybackRequiresUserGesture, true);
    m_view = new QWebEngineView();
    m_view->setAttribute(Qt::WA_DontShowOnScreen, true);
    m_view->resize(2, 2);
    m_view->setPage(m_page);
    m_view->hide();
    m_channel = new QWebChannel(this);
    m_channel->registerObject(QStringLiteral("bridge"), this);
    m_page->setWebChannel(m_channel);
    connect(m_page, &QWebEnginePage::loadFinished, this, [this](bool ok) {
        m_loading = false;
        if (!ok) {
            emit transportFailed(QStringLiteral("Wireweave transport page failed to load"));
        }
    });
    connect(m_page, &QWebEnginePage::renderProcessTerminated, this,
            [this](QWebEnginePage::RenderProcessTerminationStatus, int) {
                m_ready = false;
                emit transportFailed(QStringLiteral("Wireweave transport process stopped"));
            });
    m_loading = true;
    m_page->load(QUrl(QStringLiteral("qrc:/wire/native-wire.html")));
}

void WireTransport::start(const QString& alias, const QVariantList& files, const QString& downloadDir,
                          const QString& stateDir) {
    m_alias = alias;
    m_downloadDir = downloadDir;
    m_stateDir = stateDir;
    loadStorage();
    ensureView();
    setShareFiles(files);
    setAlias(alias);
}

void WireTransport::loadStorage() {
    m_storage.clear();
    if (m_stateDir.isEmpty()) return;
    const QString path = m_stateDir + QStringLiteral("/wire-storage.json");
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return;
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    const QJsonObject root = doc.object();
    for (auto it = root.begin(); it != root.end(); ++it) {
        if (it.value().isString()) m_storage.insert(it.key(), it.value().toString());
    }
}

void WireTransport::saveStorageNow() {
    if (m_stateDir.isEmpty()) return;
    QDir().mkpath(m_stateDir);
    QJsonObject root;
    for (auto it = m_storage.begin(); it != m_storage.end(); ++it) root.insert(it.key(), it.value());
    const QString path = m_stateDir + QStringLiteral("/wire-storage.json");
    const QString tmp = path + QStringLiteral(".tmp");
    QFile file(tmp);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) return;
    file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    file.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
    file.close();
    QFile::remove(path);
    QFile::rename(tmp, path);
}

void WireTransport::setShareFiles(const QVariantList& files) {
    m_files.clear();
    m_nextFileId = 1;
    auto assign = [this](const QVariantMap& map) -> QJsonObject {
        const QString path = map.value(QStringLiteral("path")).toString();
        if (path.isEmpty()) return {};
        const QString id = QStringLiteral("f%1").arg(m_nextFileId++);
        ShareFile sf;
        sf.path = path;
        sf.name = map.value(QStringLiteral("name")).toString();
        if (sf.name.isEmpty()) sf.name = QFileInfo(path).fileName();
        sf.size = static_cast<qint64>(map.value(QStringLiteral("size")).toDouble());
        sf.isDir = map.value(QStringLiteral("isDir")).toBool();
        m_files.insert(id, sf);
        return QJsonObject{
            {QStringLiteral("id"), id},
            {QStringLiteral("name"), sf.name},
            {QStringLiteral("size"), static_cast<double>(sf.size)},
        };
    };
    QJsonArray list;
    for (const QVariant& value : files) {
        const QJsonObject item = assign(value.toMap());
        if (!item.isEmpty()) list.append(item);
    }
    if (m_ready) {
        runJs(QStringLiteral("window.finnNative && window.finnNative.setFiles(%1)")
                  .arg(QString::fromUtf8(QJsonDocument(list).toJson(QJsonDocument::Compact))));
    } else {
        // The page requests the list via wire_bridge_ready; keep it cached.
    }
}

void WireTransport::setAlias(const QString& alias) {
    m_alias = alias;
    if (m_ready) {
        runJs(QStringLiteral("window.finnNative && window.finnNative.setAlias(%1)").arg(jsonString(alias)));
    }
}

void WireTransport::sendFiles(const QString& pubkey, const QString& label, const QString& via,
                              const QJsonArray& files) {
    if (!m_ready) {
        emit eventReceived(QJsonObject{{QStringLiteral("event"), QStringLiteral("wire_error")},
                                       {QStringLiteral("message"), QStringLiteral("transport not ready")}});
        return;
    }
    const QString filesJson = QString::fromUtf8(QJsonDocument(files).toJson(QJsonDocument::Compact));
    runJs(QStringLiteral("window.finnNative && window.finnNative.sendFiles(%1, %2, %3, %4)")
              .arg(jsonString(pubkey), jsonString(label), jsonString(via), jsonString(filesJson)));
}

void WireTransport::answerOffer(const QString& id, bool accept, const QStringList& fileIds) {
    if (!m_ready) return;
    QJsonArray ids;
    for (const QString& fid : fileIds) ids.append(fid);
    runJs(QStringLiteral("window.finnNative && window.finnNative.answerOffer(%1, %2, %3)")
              .arg(jsonString(id), accept ? QStringLiteral("true") : QStringLiteral("false"),
                   jsonString(QString::fromUtf8(QJsonDocument(ids).toJson(QJsonDocument::Compact)))));
}

void WireTransport::cancel(const QString& id) {
    if (m_ready) runJs(QStringLiteral("window.finnNative && window.finnNative.cancel(%1)").arg(jsonString(id)));
}

void WireTransport::openPairing(const QString& code, const QString& role) {
    if (m_ready) {
        runJs(QStringLiteral("window.finnNative && window.finnNative.openPairing(%1, %2)")
                  .arg(jsonString(code), jsonString(role)));
    }
}

void WireTransport::answerPair(bool accept) {
    if (m_ready) {
        runJs(QStringLiteral("window.finnNative && window.finnNative.answerPair(%1)")
                  .arg(accept ? QStringLiteral("true") : QStringLiteral("false")));
    }
}

void WireTransport::closePairing() {
    if (m_ready) runJs(QStringLiteral("window.finnNative && window.finnNative.closePairing()"));
}

void WireTransport::leaveZone() {
    if (m_ready) runJs(QStringLiteral("window.finnNative && window.finnNative.leaveZone()"));
}

void WireTransport::revokeMember(const QString& pubkey) {
    if (m_ready) {
        runJs(QStringLiteral("window.finnNative && window.finnNative.revokeMember(%1)").arg(jsonString(pubkey)));
    }
}

void WireTransport::requestQr(const QString& text) {
    if (!m_ready) return;
    const QString js = QStringLiteral("window.finnNative ? window.finnNative.qrDataUrl(%1) : ''").arg(jsonString(text));
    m_page->runJavaScript(js, [this](const QVariant& result) {
        emit qrReady(result.toString());
    });
}

void WireTransport::runJs(const QString& script) {
    if (!m_page) return;
    if (!m_ready) {
        m_pending.enqueue(script);
        if (m_pending.size() > 50) m_pending.dequeue();
        return;
    }
    m_page->runJavaScript(script);
}

void WireTransport::flushQueue() {
    while (!m_pending.isEmpty() && m_page) {
        m_page->runJavaScript(m_pending.dequeue());
    }
}

void WireTransport::event(const QString& json) {
    const QJsonDocument doc = QJsonDocument::fromJson(json.toUtf8());
    const QJsonObject obj = doc.object();
    const QString name = obj.value(QStringLiteral("event")).toString();
    if (name == QLatin1String("wire_bridge_ready")) {
        m_ready = true;
        // Hand the persisted storage and file table to the page before
        // wire.join() starts using them.
        QJsonObject storage;
        for (auto it = m_storage.begin(); it != m_storage.end(); ++it) storage.insert(it.key(), it.value());
        QJsonArray list;
        for (auto it = m_files.begin(); it != m_files.end(); ++it) {
            const ShareFile& sf = it.value();
            list.append(QJsonObject{{QStringLiteral("id"), it.key()},
                                    {QStringLiteral("name"), sf.name},
                                    {QStringLiteral("size"), static_cast<double>(sf.size)}});
        }
        const QString restore = QStringLiteral(
            "(function(){ try { const s=%1; for (const k in s) { localStorage.setItem(k, s[k]); } "
            "if (window.finnNative) { window.finnNative.setFiles(%2); window.finnNative.setAlias(%3); "
            "window.finnNative.startTransport(); } } catch(e){} })()")
            .arg(QString::fromUtf8(QJsonDocument(storage).toJson(QJsonDocument::Compact)),
                 QString::fromUtf8(QJsonDocument(list).toJson(QJsonDocument::Compact)),
                 jsonString(m_alias));
        // Storage, file table and alias must be in place before wire.join()
        // runs, so the page waits for startTransport() and we flush queued
        // native calls once restoration has executed.
        m_page->runJavaScript(restore, [this](const QVariant&) { flushQueue(); });
    }
    emit eventReceived(obj);
}

QString WireTransport::storageGet(const QString& key) {
    return m_storage.value(key);
}

void WireTransport::saveStorage(const QString& key, const QString& value) {
    if (key.isEmpty() || key.size() > 128 || value.size() > kMaxStorageValue) return;
    if (value.isEmpty()) m_storage.remove(key);
    else m_storage.insert(key, value);
    saveStorageNow();
}

QString WireTransport::readFileChunk(const QString& id, double offset, int length) {
    const auto it = m_files.constFind(id);
    if (it == m_files.cend()) return {};
    const ShareFile& sf = it.value();
    if (sf.isDir || length <= 0 || length > kMaxChunk) return {};
    const qint64 off = static_cast<qint64>(offset);
    if (off < 0 || off > sf.size) return {};
    const qint64 want = std::min<qint64>(length, sf.size - off);
    QFile file(sf.path);
    if (!file.open(QIODevice::ReadOnly)) return {};
    if (!file.seek(off)) return {};
    const QByteArray data = file.read(want);
    if (data.size() != want) return {};
    return QString::fromLatin1(data.toBase64());
}

QString WireTransport::cleanReceiveName(const QString& raw) const {
    QString name = QFileInfo(raw).fileName().trimmed();
    name.remove(QRegularExpression(QStringLiteral("[\\x00-\\x1f\\x7f]")));
    if (name.isEmpty() || name == QLatin1String(".") || name == QLatin1String("..")) {
        return QStringLiteral("received-file");
    }
    if (name.size() > 200) name = name.left(200);
    return name;
}

QString WireTransport::uniqueFinalPath(const QString& dir, const QString& wantedName,
                                       const QString& ignorePart) const {
    const QFileInfo info(wantedName);
    const QString stem = info.completeBaseName();
    const QString suffix = info.suffix().isEmpty() ? QString() : QStringLiteral(".") + info.suffix();
    QString candidate = QDir(dir).filePath(wantedName);
    int counter = 1;
    while (QFileInfo::exists(candidate)
           || (candidate + QStringLiteral(".part") != ignorePart
               && QFileInfo::exists(candidate + QStringLiteral(".part")))) {
        candidate = QDir(dir).filePath(QStringLiteral("%1 (%2)%3").arg(stem).arg(counter++).arg(suffix));
    }
    return candidate;
}

bool WireTransport::receiveNameExists(const QString& name) const {
    if (m_downloadDir.isEmpty()) return false;
    const QString cleaned = cleanReceiveName(name);
    if (cleaned.isEmpty()) return false;
    return QFileInfo::exists(QDir(m_downloadDir).filePath(cleaned));
}

QString WireTransport::beginReceiveFile(const QString& name) {
    if (m_downloadDir.isEmpty()) {
        return QString::fromUtf8(QJsonDocument(QJsonObject{{QStringLiteral("error"),
            QStringLiteral("download folder is not configured")}}).toJson(QJsonDocument::Compact));
    }
    if (!QDir().mkpath(m_downloadDir)) {
        return QString::fromUtf8(QJsonDocument(QJsonObject{{QStringLiteral("error"),
            QStringLiteral("cannot create download folder")}}).toJson(QJsonDocument::Compact));
    }
    const QString cleaned = cleanReceiveName(name);
    QDir dir(m_downloadDir);
    QString finalPath;
    QString partPath;
    for (int attempt = 0; attempt < 10000; ++attempt) {
        finalPath = uniqueFinalPath(m_downloadDir, cleaned);
        partPath = finalPath + QStringLiteral(".part");
        QFile probe(partPath);
        if (probe.open(QIODevice::WriteOnly | QIODevice::NewOnly)) {
            probe.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
            probe.close();
            break;
        }
        partPath.clear();
    }
    if (partPath.isEmpty()) {
        return QString::fromUtf8(QJsonDocument(QJsonObject{{QStringLiteral("error"),
            QStringLiteral("cannot create partial file")}}).toJson(QJsonDocument::Compact));
    }
    auto entry = QSharedPointer<ReceiveFile>::create();
    entry->id = QStringLiteral("rx%1").arg(m_nextReceiveId++);
    entry->partPath = partPath;
    entry->dir = m_downloadDir;
    entry->requestedName = cleaned;
    entry->file = QSharedPointer<QFile>::create(partPath);
    if (!entry->file->open(QIODevice::WriteOnly | QIODevice::Append)) {
        QFile::remove(partPath);
        return QString::fromUtf8(QJsonDocument(QJsonObject{{QStringLiteral("error"),
            QStringLiteral("cannot open partial file")}}).toJson(QJsonDocument::Compact));
    }
    m_receiving.insert(entry->id, entry);
    return QString::fromUtf8(QJsonDocument(QJsonObject{
        {QStringLiteral("id"), entry->id},
        {QStringLiteral("name"), QFileInfo(partPath).fileName().chopped(5)},
    }).toJson(QJsonDocument::Compact));
}

bool WireTransport::writeReceiveChunk(const QString& id, const QString& base64) {
    const auto it = m_receiving.find(id);
    if (it == m_receiving.end() || !it.value()->file) return false;
    const auto& entry = it.value();
    if (entry->failed) return false;
    const QByteArray data = QByteArray::fromBase64(base64.toLatin1());
    if (data.isEmpty() || data.size() > kMaxChunk * 16) {
        entry->failed = true;
        entry->error = QStringLiteral("invalid chunk");
        return false;
    }
    if (entry->file->write(data) != data.size()) {
        entry->failed = true;
        entry->error = QStringLiteral("write failed");
        return false;
    }
    entry->hash.addData(data);
    entry->size += data.size();
    return true;
}

QString WireTransport::closeReceiveFile(const QString& id) {
    const auto it = m_receiving.find(id);
    if (it == m_receiving.end()) {
        return QString::fromUtf8(QJsonDocument(QJsonObject{{QStringLiteral("error"),
            QStringLiteral("no such receive file")}}).toJson(QJsonDocument::Compact));
    }
    const auto entry = it.value();
    m_receiving.erase(it);
    if (entry->file) {
        entry->file->flush();
        entry->file->close();
    }
    if (entry->failed) {
        QFile::remove(entry->partPath);
        return QString::fromUtf8(QJsonDocument(QJsonObject{{QStringLiteral("error"),
            entry->error.isEmpty() ? QStringLiteral("transfer failed") : entry->error}})
            .toJson(QJsonDocument::Compact));
    }
    const QString cleaned = cleanReceiveName(entry->requestedName);
    const QString finalPath = uniqueFinalPath(entry->dir, cleaned, entry->partPath);
    if (!QFile::rename(entry->partPath, finalPath)) {
        QFile::remove(entry->partPath);
        return QString::fromUtf8(QJsonDocument(QJsonObject{{QStringLiteral("error"),
            QStringLiteral("cannot finalize file")}}).toJson(QJsonDocument::Compact));
    }
    QFile::setPermissions(finalPath, QFileDevice::ReadOwner | QFileDevice::WriteOwner |
                                        QFileDevice::ReadGroup | QFileDevice::ReadOther);
    const QString finalName = QFileInfo(finalPath).fileName();
    const QString sha = QString::fromLatin1(entry->hash.result().toHex());
    emit fileSaved(finalName, entry->size, sha);
    return QString::fromUtf8(QJsonDocument(QJsonObject{
        {QStringLiteral("name"), finalName},
        {QStringLiteral("size"), static_cast<double>(entry->size)},
        {QStringLiteral("sha256"), sha},
    }).toJson(QJsonDocument::Compact));
}

void WireTransport::abortReceiveFile(const QString& id) {
    const auto it = m_receiving.find(id);
    if (it == m_receiving.end()) return;
    const auto entry = it.value();
    m_receiving.erase(it);
    if (entry->file) {
        entry->file->close();
    }
    QFile::remove(entry->partPath);
}
