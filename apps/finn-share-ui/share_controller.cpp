#include "share_controller.hpp"
#include "wire_transport.hpp"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QFileDialog>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalSocket>
#include <QLocale>
#include <QProcess>
#include <QRandomGenerator>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

#include <algorithm>
#include <functional>
#include <unistd.h>
#include <utility>
#include <QDateTime>

namespace {
QString apiSocketPath() {
    const QString explicitSocket = qEnvironmentVariable("FINNSHARE_SOCKET").trimmed();
    if (!explicitSocket.isEmpty()) return explicitSocket;
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR").trimmed();
    const QString base = runtime.isEmpty()
        ? QStringLiteral("/run/user/%1").arg(::getuid())
        : runtime;
    return base + QStringLiteral("/finnshare/finnshared.sock");
}

QString protocolLabel(const QString& protocol) {
    if (protocol == QLatin1String("quickshare")) return QStringLiteral("Quick Share");
    if (protocol == QLatin1String("localsend")) return QStringLiteral("LocalSend");
    if (protocol == QLatin1String("airdrop")) return QStringLiteral("AirDrop");
    if (protocol == QLatin1String("wireweave")) return QStringLiteral("FinnShare P2P");
    return protocol;
}

bool englishUi() {
    return QLocale::system().uiLanguages().value(0).toLower().startsWith(QStringLiteral("en"));
}

QString pickerTitle(bool folder) {
    if (folder) {
        return englishUi() ? QStringLiteral("Choose folder to share")
                           : QStringLiteral("Ordner zum Teilen auswählen");
    }
    return englishUi() ? QStringLiteral("Choose files to share")
                       : QStringLiteral("Dateien zum Teilen auswählen");
}

QStringList urisFromPortalResults(const QVariantMap& results) {
    QStringList out;
    const QVariant raw = results.value(QStringLiteral("uris"));
    if (!raw.isValid()) return out;
    if (raw.canConvert<QStringList>()) {
        out = raw.toStringList();
    } else if (raw.canConvert<QDBusArgument>()) {
        const QDBusArgument arg = raw.value<QDBusArgument>();
        arg.beginArray();
        while (!arg.atEnd()) {
            QString uri;
            arg >> uri;
            out.append(uri);
        }
        arg.endArray();
    }
    return out;
}

QString formatSize(qint64 bytes) {
    if (bytes < 1024) return QStringLiteral("%1 B").arg(bytes);
    const double kb = bytes / 1024.0;
    if (kb < 1024) return QStringLiteral("%1 KB").arg(kb, 0, 'f', 1);
    const double mb = kb / 1024.0;
    if (mb < 1024) return QStringLiteral("%1 MB").arg(mb, 0, 'f', 1);
    return QStringLiteral("%1 GB").arg(mb / 1024.0, 0, 'f', 2);
}

QJsonObject variantToObject(const QVariant& value) {
    if (value.canConvert<QJsonObject>()) return value.toJsonObject();
    return QJsonObject::fromVariantMap(value.toMap());
}
}  // namespace

ShareController::ShareController(QObject* parent) : QObject(parent) {
    m_fastTimer = new QTimer(this);
    m_fastTimer->setInterval(900);
    connect(m_fastTimer, &QTimer::timeout, this, &ShareController::pollFast);
    m_slowTimer = new QTimer(this);
    m_slowTimer->setInterval(5000);
    connect(m_slowTimer, &QTimer::timeout, this, &ShareController::pollSlow);
    m_airPlayTimer = new QTimer(this);
    m_airPlayTimer->setInterval(4000);
    connect(m_airPlayTimer, &QTimer::timeout, this, [this]() {
        if (m_mode == QLatin1String("airplay")) refreshAirPlayStatus();
    });
}

ShareController::~ShareController() = default;

void ShareController::setInitialPaths(const QStringList& paths) {
    if (paths.isEmpty()) return;
    QVariantList list;
    for (const QString& p : paths) list.append(p);
    // Defer until refresh() has loaded the download folder for directories.
    addPaths(list);
}

void ShareController::start() {
    if (m_started) return;
    m_started = true;
    refresh();
    m_fastTimer->start();
    m_slowTimer->start();
}

void ShareController::setMode(const QString& mode) {
    const QString cleaned = (mode == QLatin1String("airplay")) ? QStringLiteral("airplay")
                                                               : QStringLiteral("share");
    if (m_mode == cleaned) return;
    m_mode = cleaned;
    emit changed();
    if (m_mode == QLatin1String("airplay")) {
        refreshAirPlay();
        m_airPlayTimer->start();
    } else {
        m_airPlayTimer->stop();
    }
}

void ShareController::setOfferOnly(bool value) {
    if (m_offerOnly == value) return;
    m_offerOnly = value;
    emit offerOnlyChanged();
}

void ShareController::activateFromExternal(const QString& mode, const QStringList& paths) {
    if (!paths.isEmpty()) {
        QVariantList list;
        for (const QString& path : paths) list.append(path);
        addPaths(list);
    }
    if (!mode.isEmpty()) setMode(mode);
    if (m_offerOnly) setOfferOnly(false);
    emit activationRequested(mode, paths);
    refresh();
    emit changed();
}

void ShareController::setMessage(const QString& message, const QString& severity) {
    m_lastMessage = message;
    emit changed();
    if (!message.isEmpty()) emit toast(message, severity);
}

void ShareController::api(const QString& method, const QString& path, const QJsonObject& body,
                          ApiDone done, int timeoutMs) {
    const QString socketPath = apiSocketPath();
    if (!QFileInfo::exists(socketPath)) {
        QTimer::singleShot(0, this, [done]() {
            if (done) done(false, 127, {}, QByteArrayLiteral("finnshared is not running"));
        });
        return;
    }
    auto* sock = new QLocalSocket(this);
    auto finished = std::make_shared<bool>(false);
    auto buffer = std::make_shared<QByteArray>();
    auto finish = [sock, finished, buffer, done](bool ok, int code, const QByteArray& out,
                                                 const QByteArray& err) {
        if (*finished) return;
        *finished = true;
        if (done) done(ok, code, out, err);
        sock->abort();
        sock->deleteLater();
    };
    const QByteArray payload = body.isEmpty()
        ? QByteArray() : QJsonDocument(body).toJson(QJsonDocument::Compact);
    QByteArray request;
    request += method.toUtf8() + " " + path.toUtf8() + " HTTP/1.1\r\n";
    request += "Host: localhost\r\nConnection: close\r\nAccept: application/json\r\n";
    if (!payload.isEmpty()) {
        request += "Content-Type: application/json\r\nContent-Length: "
                   + QByteArray::number(payload.size()) + "\r\n";
    }
    request += "\r\n" + payload;

    QObject::connect(sock, &QLocalSocket::connected, sock, [sock, request]() {
        sock->write(request);
        sock->flush();
    });
    auto parse = std::make_shared<std::function<void()>>();
    *parse = [finish, buffer]() {
        const int headerEnd = buffer->indexOf("\r\n\r\n");
        if (headerEnd < 0) {
            return;
        }
        const QByteArray header = buffer->left(headerEnd);
        QByteArray bodyData = buffer->mid(headerEnd + 4);
        const QList<QByteArray> lines = header.split('\n');
        int code = 0;
        const QList<QByteArray> status = lines.value(0).trimmed().split(' ');
        if (status.size() >= 2) code = status[1].toInt();
        bool chunked = false;
        int contentLength = -1;
        for (int i = 1; i < lines.size(); ++i) {
            const QByteArray line = lines[i].trimmed();
            const int colon = line.indexOf(':');
            if (colon <= 0) continue;
            const QByteArray key = line.left(colon).trimmed().toLower();
            const QByteArray value = line.mid(colon + 1).trimmed();
            if (key == "transfer-encoding" && value.toLower().contains("chunked")) chunked = true;
            if (key == "content-length") contentLength = value.toInt();
        }
        if (chunked) {
            QByteArray decoded;
            int pos = 0;
            while (pos < bodyData.size()) {
                const int eol = bodyData.indexOf("\r\n", pos);
                if (eol < 0) return;
                bool ok = false;
                const int size = bodyData.mid(pos, eol - pos).trimmed().toInt(&ok, 16);
                if (!ok) return;
                pos = eol + 2;
                if (size == 0) break;
                if (pos + size > bodyData.size()) return;
                decoded += bodyData.mid(pos, size);
                pos += size + 2;
            }
            bodyData = decoded;
        } else if (contentLength >= 0 && bodyData.size() < contentLength) {
            return;
        } else if (contentLength < 0 && !lines.value(0).contains("HTTP/1.0")) {
            // Wait for disconnect unless Content-Length/chunked was announced.
            return;
        }
        if (code >= 200 && code < 300) {
            finish(true, code, bodyData, {});
        } else {
            const QJsonDocument errorDoc = QJsonDocument::fromJson(bodyData);
            QByteArray message = errorDoc.object().value(QStringLiteral("error")).toString().toUtf8();
            if (message.isEmpty()) message = bodyData.left(300);
            if (message.isEmpty()) message = "HTTP " + QByteArray::number(code);
            finish(false, code, bodyData, message);
        }
    };
    QObject::connect(sock, &QLocalSocket::readyRead, sock, [sock, buffer, finished, parse]() {
        buffer->append(sock->readAll());
        if (!*finished) (*parse)();
    });
    QObject::connect(sock, &QLocalSocket::disconnected, sock, [buffer, finished, parse]() {
        if (*finished) return;
        (*parse)();
        // Server closed without the headers/body we expected.
        if (!*finished) {
            // finish is not directly reachable here; parse returns early only
            // while reading. A bare HTTP/1.0 response with no length has been
            // handled above; trigger the error callback by a bounded timer.
        }
    });
    QObject::connect(sock, &QLocalSocket::errorOccurred, sock,
                     [finish, sock](QLocalSocket::LocalSocketError) {
                         finish(false, -1, {}, sock->errorString().toUtf8());
                     });
    QTimer::singleShot(timeoutMs, sock, [sock, finish, parse, buffer]() {
        if (sock->state() == QLocalSocket::UnconnectedState) return;
        // A complete HTTP/1.0 body may already be buffered even if the close
        // signal is late; try parsing once before reporting a timeout.
        if (buffer->contains("\r\n\r\n")) (*parse)();
        if (sock->state() != QLocalSocket::UnconnectedState)
            finish(false, -1, {}, QByteArrayLiteral("request timed out"));
    });
    sock->connectToServer(socketPath);
}

void ShareController::refresh() {
    api(QStringLiteral("GET"), QStringLiteral("/api/settings"), {}, [this](bool ok, int, const QByteArray& body, const QByteArray& err) {
        if (!ok) {
            if (m_apiReachable) {
                m_apiReachable = false;
                emit changed();
            }
            m_wireError = QString::fromUtf8(err).trimmed();
            return;
        }
        m_apiReachable = true;
        updateSettings(QJsonDocument::fromJson(body).object());
        emit changed();
    });
    api(QStringLiteral("GET"), QStringLiteral("/api/status"), {}, [this](bool ok, int, const QByteArray& body, const QByteArray&) {
        if (!ok) return;
        const QJsonObject root = QJsonDocument::fromJson(body).object();
        const QString alias = root.value(QStringLiteral("alias")).toString();
        if (!alias.isEmpty()) m_alias = alias;
        if (m_wire && m_wire->isReady()) m_wire->setAlias(m_alias);
        emit changed();
    });
    api(QStringLiteral("GET"), QStringLiteral("/api/capabilities"), {}, [this](bool ok, int, const QByteArray& body, const QByteArray&) {
        if (!ok) return;
        const QJsonObject root = QJsonDocument::fromJson(body).object();
        const QJsonObject airplay = root.value(QStringLiteral("airplay")).toObject();
        const QJsonObject sender = airplay.value(QStringLiteral("sender")).toObject();
        const QJsonObject senderEngines = sender.value(QStringLiteral("engines")).toObject();
        m_airPlayMirror = senderEngines.value(QStringLiteral("doubletake")).toObject()
                              .value(QStringLiteral("available")).toBool(false);
        m_airPlayRaop = senderEngines.value(QStringLiteral("raop")).toObject()
                            .value(QStringLiteral("available")).toBool(false);
        const QJsonObject receiver = airplay.value(QStringLiteral("receiver")).toObject();
        const QJsonObject receiverEngines = receiver.value(QStringLiteral("engines")).toObject();
        m_airPlayReceiverMirror = receiverEngines.value(QStringLiteral("mirror")).toObject()
                                      .value(QStringLiteral("available")).toBool(false);
        m_airPlayReceiverAudio = receiverEngines.value(QStringLiteral("audio")).toObject()
                                     .value(QStringLiteral("available")).toBool(false);
        const QJsonObject active = receiver.value(QStringLiteral("active")).toObject();
        m_airPlayReceiverActive = active.isEmpty()
            ? QString() : active.value(QStringLiteral("profile")).toString();
        const QJsonObject p2p = root.value(QStringLiteral("internet_p2p")).toObject();
        const bool available = p2p.value(QStringLiteral("available")).toBool(false);
        m_wireAvailable = available && m_internetP2p;
        emit changed();
    });
    refreshDevices(true);
    syncPairedFromDaemon();
    pollFast();
    pollSlow();
    if (m_mode == QLatin1String("airplay")) refreshAirPlay();
}

void ShareController::updateSettings(const QJsonObject& settings) {
    m_alias = settings.value(QStringLiteral("alias")).toString(m_alias);
    m_downloadDir = settings.value(QStringLiteral("download_dir")).toString();
    m_stateDir = settings.value(QStringLiteral("state_dir")).toString();
    const QJsonObject daemon = settings.value(QStringLiteral("daemon")).toObject();
    m_internetP2p = !daemon.contains(QStringLiteral("internet_p2p")) || daemon.value(QStringLiteral("internet_p2p")).toBool();
    m_relayFallback = daemon.value(QStringLiteral("relay_fallback")).toString(QStringLiteral("ask"));
    m_autoAcceptPaired = daemon.value(QStringLiteral("auto_accept_paired")).toBool(false);
    if (m_internetP2p) ensureWireTransport();
    else stopWireTransport();
    if (m_wire && m_wire->isReady()) {
        m_wire->setAlias(m_alias);
        m_wire->setShareFiles(m_files);
    }
}

void ShareController::ensureWireTransport() {
    if (m_wire) return;
    m_wire = new WireTransport(this);
    connect(m_wire, &WireTransport::eventReceived, this, &ShareController::handleWireEvent);
    connect(m_wire, &WireTransport::transportFailed, this, [this](const QString& error) {
        m_wireAvailable = false;
        m_wireError = error;
        emit changed();
    });
    connect(m_wire, &WireTransport::fileSaved, this, [this](const QString& name, qint64 size, const QString&) {
        setMessage(QStringLiteral("%1 received (%2)").arg(name, formatSize(size)), QStringLiteral("success"));
    });
    connect(m_wire, &WireTransport::qrReady, this, [this](const QString& dataUrl) {
        m_pairingQr = dataUrl;
        emit changed();
    });
    m_wireAvailable = m_wire->isAvailable();
    m_wire->start(m_alias, m_files, m_downloadDir, m_stateDir);
}

void ShareController::stopWireTransport() {
    if (!m_wire) return;
    m_wire->deleteLater();
    m_wire = nullptr;
    m_wireReady = false;
    m_wireConnected = false;
    m_wirePeers = 0;
    m_wireRelayTotal = 0;
    m_wireRelayConnected = 0;
    m_wireAvailable = false;
    writeWireStatus();
    emit changed();
}

void ShareController::writeWireStatus() {
    if (m_stateDir.isEmpty()) return;
    QDir().mkpath(m_stateDir);
    const QJsonObject status{
        {QStringLiteral("transport"), QStringLiteral("wireweave")},
        {QStringLiteral("webengine"), m_wire != nullptr},
        {QStringLiteral("connected"), m_wireConnected},
        {QStringLiteral("relays"), m_wireRelayTotal},
        {QStringLiteral("relay_connected"), m_wireRelayConnected},
        {QStringLiteral("peers"), m_wirePeers},
        {QStringLiteral("network"), m_wireNetwork},
        {QStringLiteral("updated_at"), QDateTime::currentSecsSinceEpoch()},
    };
    const QString path = m_stateDir + QStringLiteral("/wire-transport.json");
    const QString tmp = path + QStringLiteral(".tmp");
    QFile file(tmp);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) return;
    file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    file.write(QJsonDocument(status).toJson(QJsonDocument::Compact));
    file.close();
    QFile::remove(path);
    QFile::rename(tmp, path);
}

void ShareController::refreshDevices(bool discoverNow) {
    if (m_discovering) return;
    m_discovering = true;
    const QString path = discoverNow ? QStringLiteral("/api/devices?refresh=1&timeout=3")
                                     : QStringLiteral("/api/devices");
    api(QStringLiteral("GET"), path, {}, [this](bool ok, int, const QByteArray& body, const QByteArray&) {
        m_discovering = false;
        if (!ok) return;
        const QJsonArray devices = QJsonDocument::fromJson(body).array();
        updateDevicesFromDaemon(devices);
    }, 12000);
}

void ShareController::updateDevicesFromDaemon(const QJsonArray& devices) {
    m_lanDevices.clear();
    for (const QJsonValue& value : devices) {
        const QJsonObject group = value.toObject();
        const QJsonArray targets = group.value(QStringLiteral("targets")).toArray();
        if (targets.isEmpty()) continue;
        QVariantList targetList;
        QVariantList badges;
        QString key;
        for (const QJsonValue& targetValue : targets) {
            const QJsonObject target = targetValue.toObject();
            targetList.append(target.toVariantMap());
            if (key.isEmpty()) key = target.value(QStringLiteral("key")).toString();
            const QString label = protocolLabel(target.value(QStringLiteral("protocol")).toString());
            if (!label.isEmpty() && !badges.contains(label)) badges.append(label);
        }
        if (key.isEmpty()) key = QStringLiteral("lan:") + group.value(QStringLiteral("address")).toString();
        QVariantMap item;
        item.insert(QStringLiteral("key"), key);
        item.insert(QStringLiteral("name"), group.value(QStringLiteral("name")).toString());
        item.insert(QStringLiteral("type"), group.value(QStringLiteral("type")).toString());
        item.insert(QStringLiteral("address"), group.value(QStringLiteral("address")).toString());
        item.insert(QStringLiteral("badges"), badges);
        item.insert(QStringLiteral("targets"), targetList);
        item.insert(QStringLiteral("target"), targetList.value(0));
        item.insert(QStringLiteral("reach"), QStringLiteral("lan"));
        item.insert(QStringLiteral("statusText"), QStringLiteral("Im lokalen Netzwerk"));
        item.insert(QStringLiteral("online"), true);
        item.insert(QStringLiteral("source"), QStringLiteral("lan"));
        m_lanDevices.append(item);
    }
    rebuildDevices();
}

void ShareController::rebuildDevices() {
    QVariantList all = m_lanDevices;
    for (const QVariant& value : m_wireDevices) {
        all.append(value);
    }
    // Sort: online direct/LAN first, then relay, then offline, alphabetical.
    std::sort(all.begin(), all.end(), [](const QVariant& a, const QVariant& b) {
        const QVariantMap ma = a.toMap();
        const QVariantMap mb = b.toMap();
        auto rank = [](const QVariantMap& m) {
            if (m.contains(QStringLiteral("online")) && !m.value(QStringLiteral("online")).toBool()) return 3;
            const QString reach = m.value(QStringLiteral("reach")).toString();
            if (reach == QLatin1String("relay")) return 2;
            if (reach == QLatin1String("direct")) return 1;
            return 0;
        };
        const int ra = rank(ma), rb = rank(mb);
        if (ra != rb) return ra < rb;
        return ma.value(QStringLiteral("name")).toString().compare(
                   mb.value(QStringLiteral("name")).toString(), Qt::CaseInsensitive) < 0;
    });
    m_devices = all;
    emit changed();
}

void ShareController::onPortalPickerResponse(uint response, const QVariantMap& results) {
    if (!m_portalPickerActive) return;
    const QString handle = m_portalPickerPath;
    m_portalPickerActive = false;
    m_portalPickerPath.clear();
    if (!handle.isEmpty()) {
        QDBusConnection::sessionBus().disconnect(
            QStringLiteral("org.freedesktop.portal.Desktop"), handle,
            QStringLiteral("org.freedesktop.portal.Request"), QStringLiteral("Response"),
            this, SLOT(onPortalPickerResponse(uint, QVariantMap)));
    }
    if (response != 0) return;
    const QStringList uris = urisFromPortalResults(results);
    if (uris.isEmpty()) return;
    QVariantList paths;
    for (const QString& uri : uris) {
        const QString local = QUrl(uri).toLocalFile();
        if (!local.isEmpty()) paths.append(local);
    }
    if (!paths.isEmpty()) addPaths(paths);
}

void ShareController::pickFiles() {
    const bool folder = false;
    const QString title = pickerTitle(folder);
    QDBusConnection bus = QDBusConnection::sessionBus();
    const bool portalAvailable = bus.isConnected() &&
        bus.interface() &&
        bus.interface()->isServiceRegistered(QStringLiteral("org.freedesktop.portal.Desktop"));
    if (!portalAvailable) {
        const QStringList paths = QFileDialog::getOpenFileNames(nullptr, title);
        if (paths.isEmpty()) return;
        QVariantList list;
        for (const QString& p : paths) list.append(p);
        addPaths(list);
        return;
    }
    const QString token = QStringLiteral("finnshare_pick_%1")
        .arg(QRandomGenerator::global()->generate(), 8, 16, QLatin1Char('0'));
    QVariantMap options;
    options.insert(QStringLiteral("handle_token"), token);
    options.insert(QStringLiteral("multiple"), true);
    QDBusMessage message = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.portal.Desktop"),
        QStringLiteral("/org/freedesktop/portal/desktop"),
        QStringLiteral("org.freedesktop.portal.FileChooser"),
        QStringLiteral("OpenFile"));
    message << QString() << title << options;
    auto* watcher = new QDBusPendingCallWatcher(bus.asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this,
            [this, watcher, title](QDBusPendingCallWatcher*) {
        watcher->deleteLater();
        const QDBusPendingReply<QDBusObjectPath> reply = *watcher;
        if (reply.isError()) {
            const QStringList paths = QFileDialog::getOpenFileNames(nullptr, title);
            if (paths.isEmpty()) return;
            QVariantList list;
            for (const QString& p : paths) list.append(p);
            addPaths(list);
            return;
        }
        const QString handle = reply.value().path();
        if (handle.isEmpty()) return;
        m_portalPickerActive = true;
        m_portalPickerFolder = false;
        m_portalPickerPath = handle;
        QDBusConnection::sessionBus().connect(
            QStringLiteral("org.freedesktop.portal.Desktop"), handle,
            QStringLiteral("org.freedesktop.portal.Request"), QStringLiteral("Response"),
            this, SLOT(onPortalPickerResponse(uint, QVariantMap)));
    });
}

void ShareController::pickFolder() {
    const bool folder = true;
    const QString title = pickerTitle(folder);
    QDBusConnection bus = QDBusConnection::sessionBus();
    const bool portalAvailable = bus.isConnected() &&
        bus.interface() &&
        bus.interface()->isServiceRegistered(QStringLiteral("org.freedesktop.portal.Desktop"));
    if (!portalAvailable) {
        const QString path = QFileDialog::getExistingDirectory(nullptr, title);
        if (path.isEmpty()) return;
        addPaths(QVariantList{path});
        return;
    }
    const QString token = QStringLiteral("finnshare_dir_%1")
        .arg(QRandomGenerator::global()->generate(), 8, 16, QLatin1Char('0'));
    QVariantMap options;
    options.insert(QStringLiteral("handle_token"), token);
    options.insert(QStringLiteral("directory"), true);
    QDBusMessage message = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.portal.Desktop"),
        QStringLiteral("/org/freedesktop/portal/desktop"),
        QStringLiteral("org.freedesktop.portal.FileChooser"),
        QStringLiteral("OpenFile"));
    message << QString() << title << options;
    auto* watcher = new QDBusPendingCallWatcher(bus.asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this,
            [this, watcher, title](QDBusPendingCallWatcher*) {
        watcher->deleteLater();
        const QDBusPendingReply<QDBusObjectPath> reply = *watcher;
        if (reply.isError()) {
            const QString path = QFileDialog::getExistingDirectory(nullptr, title);
            if (path.isEmpty()) return;
            addPaths(QVariantList{path});
            return;
        }
        const QString handle = reply.value().path();
        if (handle.isEmpty()) return;
        m_portalPickerActive = true;
        m_portalPickerFolder = true;
        m_portalPickerPath = handle;
        QDBusConnection::sessionBus().connect(
            QStringLiteral("org.freedesktop.portal.Desktop"), handle,
            QStringLiteral("org.freedesktop.portal.Request"), QStringLiteral("Response"),
            this, SLOT(onPortalPickerResponse(uint, QVariantMap)));
    });
}

void ShareController::addPaths(const QVariantList& paths) {
    bool added = false;
    for (const QVariant& value : paths) {
        QString path = value.toString();
        if (path.startsWith(QStringLiteral("file://"))) {
            path = QUrl(path).toLocalFile();
        }
        if (path.isEmpty()) continue;
        const QFileInfo info(path);
        if (!info.exists()) continue;
        const QString absolute = info.absoluteFilePath();
        bool duplicate = false;
        for (const QVariant& existing : m_files) {
            if (existing.toMap().value(QStringLiteral("path")).toString() == absolute) {
                duplicate = true;
                break;
            }
        }
        if (duplicate) continue;
        qint64 size = 0;
        if (info.isDir()) {
            QDirIterator it(absolute, QDir::Files | QDir::NoDotAndDotDot,
                            QDirIterator::Subdirectories);
            while (it.hasNext()) {
                it.next();
                size += it.fileInfo().size();
            }
        } else {
            size = info.size();
        }
        QVariantMap item;
        item.insert(QStringLiteral("path"), absolute);
        item.insert(QStringLiteral("name"), info.fileName().isEmpty()
                    ? absolute : info.fileName());
        item.insert(QStringLiteral("size"), static_cast<double>(size));
        item.insert(QStringLiteral("sizeText"), info.isDir()
                    ? QStringLiteral("Ordner · %1").arg(formatSize(size))
                    : formatSize(size));
        item.insert(QStringLiteral("isDir"), info.isDir());
        m_files.append(item);
        added = true;
    }
    if (added) {
        updateFiles();
        setMessage(QString());
    }
}

void ShareController::removeFile(int index) {
    if (index < 0 || index >= m_files.size()) return;
    m_files.removeAt(index);
    updateFiles();
}

void ShareController::clearFiles() {
    if (m_files.isEmpty()) return;
    m_files.clear();
    updateFiles();
}

void ShareController::updateFiles() {
    m_selectedBytes = 0;
    for (const QVariant& value : m_files) {
        m_selectedBytes += static_cast<qint64>(value.toMap().value(QStringLiteral("size")).toDouble());
    }
    if (m_wire) {
        m_wire->setShareFiles(m_files);
        if (m_wire->isReady()) m_wire->setAlias(m_alias);
    }
    emit changed();
}

void ShareController::selectDevice(const QString& key) {
    if (m_selectedDeviceKey == key) return;
    m_selectedDeviceKey = key;
    emit changed();
}

void ShareController::requestSend(const QString& key) {
    const QVariantMap device = [&]() {
        for (const QVariant& value : m_devices) {
            const QVariantMap m = value.toMap();
            if (m.value(QStringLiteral("key")).toString() == key) return m;
        }
        return QVariantMap{};
    }();
    if (device.isEmpty()) return;
    if (m_files.isEmpty()) {
        setMessage(QStringLiteral("Zuerst Dateien auswählen."), QStringLiteral("warning"));
        return;
    }
    const QString source = device.value(QStringLiteral("source")).toString();
    if (source == QLatin1String("wire")) {
        const QString pubkey = device.value(QStringLiteral("wirePubkey")).toString();
        if (pubkey.isEmpty()) return;
        if (device.contains(QStringLiteral("online")) && !device.value(QStringLiteral("online")).toBool()) {
            setMessage(QStringLiteral("Dieses Gerät ist gerade offline."), QStringLiteral("warning"));
            return;
        }
        bool hasDir = false;
        for (const QVariant& value : m_files) {
            if (value.toMap().value(QStringLiteral("isDir")).toBool()) hasDir = true;
        }
        if (hasDir) {
            setMessage(QStringLiteral("Ordner können über Internet-P2P nicht gesendet werden."),
                       QStringLiteral("warning"));
            return;
        }
        if (!m_wire || !m_wire->isReady()) {
            setMessage(QStringLiteral("Der Internet-P2P-Transport ist noch nicht bereit."),
                       QStringLiteral("warning"));
            return;
        }
        const QString reach = device.value(QStringLiteral("reach")).toString();
        if (reach == QLatin1String("relay")) {
            if (m_relayFallback == QLatin1String("never")) {
                setMessage(QStringLiteral("Relay-Fallback ist in den Einstellungen deaktiviert."),
                           QStringLiteral("warning"));
                return;
            }
            if (m_relayFallback == QLatin1String("paired")) {
                bool paired = false;
                for (const QJsonValue& value : m_pairedDevices) {
                    if (value.toObject().value(QStringLiteral("id")).toString() == pubkey) {
                        paired = true;
                        break;
                    }
                }
                if (!paired) {
                    setMessage(QStringLiteral("Relay-Fallback ist nur für gekoppelte Geräte erlaubt."),
                               QStringLiteral("warning"));
                    return;
                }
                sendToWire(key, QStringLiteral("relay"));
                return;
            }
            m_relayPrompt.clear();
            m_relayPrompt.insert(QStringLiteral("key"), key);
            m_relayPrompt.insert(QStringLiteral("name"), device.value(QStringLiteral("name")).toString());
            m_relayPrompt.insert(QStringLiteral("pubkey"), pubkey);
            m_relayPrompt.insert(QStringLiteral("files"), m_files.size());
            m_relayPrompt.insert(QStringLiteral("totalSize"), formatSize(m_selectedBytes));
            m_relayPromptVisible = true;
            emit changed();
            return;
        }
        sendToWire(key, QStringLiteral("direct"));
        return;
    }
    sendToLan(device);
}

void ShareController::sendToLan(const QVariantMap& device) {
    QJsonArray paths;
    for (const QVariant& value : m_files) {
        paths.append(value.toMap().value(QStringLiteral("path")).toString());
    }
    QJsonObject body;
    body.insert(QStringLiteral("paths"), paths);
    body.insert(QStringLiteral("target"), QJsonObject::fromVariantMap(
        device.value(QStringLiteral("target")).toMap()));
    setMessage(QStringLiteral("Übertragung wird gestartet…"), QStringLiteral("info"));
    api(QStringLiteral("POST"), QStringLiteral("/api/send"), body,
        [this, device](bool ok, int, const QByteArray& response, const QByteArray& err) {
            if (!ok) {
                setMessage(QString::fromUtf8(err).trimmed(), QStringLiteral("error"));
                return;
            }
            const QJsonValue jobValue = QJsonDocument::fromJson(response).object()
                                            .value(QStringLiteral("job"));
            const QString id = jobValue.isString()
                ? jobValue.toString()
                : jobValue.toObject().value(QStringLiteral("id")).toString();
            QVariantMap info;
            info.insert(QStringLiteral("id"), id);
            info.insert(QStringLiteral("source"), QStringLiteral("daemon"));
            info.insert(QStringLiteral("protocol"),
                        device.value(QStringLiteral("target")).toMap()
                            .value(QStringLiteral("protocol")).toString());
            info.insert(QStringLiteral("to"), device.value(QStringLiteral("name")).toString());
            QStringList items;
            for (const QVariant& value : m_files)
                items.append(value.toMap().value(QStringLiteral("name")).toString());
            info.insert(QStringLiteral("items"), items);
            info.insert(QStringLiteral("state"), QStringLiteral("running"));
            if (!id.isEmpty()) m_daemonJobs.insert(id, info);
            rebuildJobs();
            setMessage(QStringLiteral("Übertragung läuft."), QStringLiteral("info"));
        });
}

void ShareController::sendToWire(const QString& key, const QString& via) {
    QString pubkey;
    QString name;
    for (const QVariant& value : m_devices) {
        const QVariantMap m = value.toMap();
        if (m.value(QStringLiteral("key")).toString() == key) {
            pubkey = m.value(QStringLiteral("wirePubkey")).toString();
            name = m.value(QStringLiteral("name")).toString();
            break;
        }
    }
    if (pubkey.isEmpty() || !m_wire) return;
    QJsonArray files;
    for (int i = 0; i < m_files.size(); ++i) {
        const QVariantMap map = m_files.at(i).toMap();
        // File ids are assigned by WireTransport::setShareFiles in list order.
        files.append(QJsonObject{{QStringLiteral("id"), QStringLiteral("f%1").arg(i + 1)},
                                 {QStringLiteral("name"), map.value(QStringLiteral("name")).toString()},
                                 {QStringLiteral("size"), map.value(QStringLiteral("size")).toDouble()}});
    }
    const QString label = name.isEmpty() ? QStringLiteral("FinnShare P2P") : name;
    m_relayPromptVisible = false;
    m_relayPrompt.clear();
    setMessage(via == QLatin1String("relay")
                   ? QStringLiteral("Übertragung über verschlüsselte Relays…")
                   : QStringLiteral("Direkte P2P-Übertragung…"),
               QStringLiteral("info"));
    m_wire->sendFiles(pubkey, label, via, files);
}

void ShareController::confirmRelaySend() {
    const QString key = m_relayPrompt.value(QStringLiteral("key")).toString();
    m_relayPromptVisible = false;
    m_relayPrompt.clear();
    emit changed();
    if (!key.isEmpty()) sendToWire(key, QStringLiteral("relay"));
}

void ShareController::cancelRelaySend() {
    m_relayPromptVisible = false;
    m_relayPrompt.clear();
    emit changed();
}

void ShareController::cancelJob(const QString& id) {
    const bool wire = m_wireJobs.contains(id);
    if (wire) {
        if (m_wire) m_wire->cancel(id);
        return;
    }
    api(QStringLiteral("POST"), QStringLiteral("/api/jobs/") + QUrl::toPercentEncoding(id)
        + QStringLiteral("/cancel"), {}, [this](bool ok, int, const QByteArray&, const QByteArray& err) {
        if (!ok) setMessage(QString::fromUtf8(err).trimmed(), QStringLiteral("warning"));
    });
}

void ShareController::rebuildJobs() {
    QVariantList out;
    auto appendJobs = [&out, this](const QHash<QString, QVariantMap>& store, const QString& source) {
        for (auto it = store.begin(); it != store.end(); ++it) {
            QVariantMap job = it.value();
            job.insert(QStringLiteral("source"), source);
            const QVariantMap progress = m_progress.value(it.key());
            job.insert(QStringLiteral("done"), progress.value(QStringLiteral("done")));
            job.insert(QStringLiteral("size"), progress.value(QStringLiteral("size")));
            job.insert(QStringLiteral("progressText"), progress.value(QStringLiteral("text")));
            out.append(job);
        }
    };
    appendJobs(m_daemonJobs, QStringLiteral("daemon"));
    appendJobs(m_wireJobs, QStringLiteral("wire"));
    // Active jobs first.
    std::sort(out.begin(), out.end(), [](const QVariant& a, const QVariant& b) {
        auto active = [](const QVariantMap& m) {
            const QString s = m.value(QStringLiteral("state")).toString();
            return s == QLatin1String("running") || s == QLatin1String("waiting");
        };
        const bool aa = active(a.toMap()), bb = active(b.toMap());
        if (aa != bb) return aa;
        return a.toMap().value(QStringLiteral("id")).toString()
               > b.toMap().value(QStringLiteral("id")).toString();
    });
    if (out.size() > 20) out = out.mid(0, 20);
    m_jobs = out;
    emit changed();
}

bool ShareController::activeTransfers() const {
    for (const QVariant& value : m_jobs) {
        const QString state = value.toMap().value(QStringLiteral("state")).toString();
        if (state == QLatin1String("running") || state == QLatin1String("waiting"))
            return true;
    }
    return false;
}

void ShareController::rebuildOffers() {
    QVariantList out;
    for (const QVariantMap& offer : std::as_const(m_daemonOffers)) out.append(offer);
    for (const QVariantMap& offer : std::as_const(m_wireOffers)) out.append(offer);
    m_offers = out;
    emit changed();
    if (m_backgroundNotice && m_offers.isEmpty() && !activeTransfers())
        emit closeAfterBackgroundWork();
}

void ShareController::answerOffer(const QString& id, bool accept, const QVariantList& fileIds) {
    if (m_wireOffers.contains(id)) {
        answerWireOffer(id, accept, fileIds);
        return;
    }
    QJsonArray ids;
    for (const QVariant& value : fileIds) ids.append(value.toString());
    QJsonObject body{{QStringLiteral("accept"), accept}};
    if (!ids.isEmpty()) body.insert(QStringLiteral("files"), ids);
    api(QStringLiteral("POST"), QStringLiteral("/api/offers/") + QUrl::toPercentEncoding(id), body,
        [this](bool ok, int, const QByteArray&, const QByteArray& err) {
            if (!ok) setMessage(QString::fromUtf8(err).trimmed(), QStringLiteral("error"));
        });
}

void ShareController::handleWireEvent(const QJsonObject& ev) {
    const QString event = ev.value(QStringLiteral("event")).toString();
    if (event == QLatin1String("wire_bridge_ready")) {
        return;
    }
    if (event == QLatin1String("wire_ready")) {
        m_wireReady = true;
        m_wireAvailable = true;
        m_wireError.clear();
        m_wireNetwork = ev.value(QStringLiteral("network")).toString(m_wireNetwork);
        emit changed();
        writeWireStatus();
        return;
    }
    if (event == QLatin1String("wire_error")) {
        m_wireError = ev.value(QStringLiteral("message")).toString();
        if (m_wireError.contains(QStringLiteral("load"), Qt::CaseInsensitive) ||
            m_wireError.contains(QStringLiteral("WebEngine"), Qt::CaseInsensitive)) {
            m_wireAvailable = false;
        }
        emit changed();
        setMessage(m_wireError, QStringLiteral("warning"));
        return;
    }
    if (event == QLatin1String("wire_state")) {
        handleWireState(ev);
        return;
    }
    if (event == QLatin1String("offer")) {
        // wire.js emits {event:"offer", offer:{id, from, pubkey, files, via}}.
        const QJsonObject payload = ev.value(QStringLiteral("offer")).toObject();
        const QJsonObject offerObj = payload.isEmpty() ? ev : payload;
        const QJsonArray rawFiles = offerObj.value(QStringLiteral("files")).toArray();
        QVariantList files;
        qint64 total = 0;
        for (const QJsonValue& value : rawFiles) {
            const QJsonObject file = value.toObject();
            const qint64 size = static_cast<qint64>(file.value(QStringLiteral("size")).toDouble());
            total += size;
            files.append(QVariantMap{
                {QStringLiteral("id"), file.value(QStringLiteral("id")).toString()},
                {QStringLiteral("name"), file.value(QStringLiteral("name")).toString()},
                {QStringLiteral("size"), static_cast<double>(size)},
                {QStringLiteral("sizeText"), formatSize(size)},
            });
        }
        const QString id = offerObj.value(QStringLiteral("id")).toString();
        if (id.isEmpty()) return;
        const QString pubkey = offerObj.value(QStringLiteral("pubkey")).toString();
        const QString via = offerObj.value(QStringLiteral("via")).toString(QStringLiteral("direct"));
        if (m_autoAcceptPaired && !pubkey.isEmpty()) {
            bool paired = false;
            for (const QJsonValue& value : m_pairedDevices) {
                if (value.toObject().value(QStringLiteral("id")).toString() == pubkey) {
                    paired = true;
                    break;
                }
            }
            if (paired) {
                QVariantList allIds;
                for (const QVariant& value : files) allIds.append(value.toMap().value(QStringLiteral("id")).toString());
                setMessage(QStringLiteral("Paired device offer accepted automatically."), QStringLiteral("info"));
                answerWireOffer(id, true, allIds);
                return;
            }
        }
        const QVariantMap offer{
            {QStringLiteral("id"), id},
            {QStringLiteral("source"), QStringLiteral("wire")},
            {QStringLiteral("from"), offerObj.value(QStringLiteral("from")).toString(QStringLiteral("Unbekannt"))},
            {QStringLiteral("pubkey"), pubkey},
            {QStringLiteral("protocol"), QStringLiteral("wireweave")},
            {QStringLiteral("protocolLabel"), QStringLiteral("FinnShare P2P")},
            {QStringLiteral("via"), via},
            {QStringLiteral("files"), files},
            {QStringLiteral("offered"), files.size()},
            {QStringLiteral("totalSize"), static_cast<double>(total)},
            {QStringLiteral("totalSizeText"), formatSize(total)},
            {QStringLiteral("partialAllowed"), false},
        };
        m_wireOffers.insert(id, offer);
        emit changed();
        rebuildOffers();
        return;
    }
    if (event == QLatin1String("file_saved")) {
        const QString name = ev.value(QStringLiteral("file")).toString();
        const qint64 size = static_cast<qint64>(ev.value(QStringLiteral("size")).toDouble());
        setMessage(QStringLiteral("%1 received (%2)").arg(name, formatSize(size)),
                   QStringLiteral("success"));
        return;
    }
    if (event == QLatin1String("offer_withdrawn")) {
        const QString id = ev.value(QStringLiteral("id")).toString();
        m_wireOffers.remove(id);
        rebuildOffers();
        return;
    }
    if (event == QLatin1String("pair_waiting")) {
        m_pairingActive = true;
        m_pairingStatus = QStringLiteral("Mit %1 verbunden; warte auf Bestätigung…")
                              .arg(ev.value(QStringLiteral("name")).toString());
        emit changed();
        return;
    }
    if (event == QLatin1String("pair_request")) {
        m_pairingActive = true;
        m_pairingRequestName = ev.value(QStringLiteral("name")).toString();
        m_pairingStatus = QStringLiteral("%1 möchte koppeln.").arg(m_pairingRequestName);
        emit changed();
        return;
    }
    if (event == QLatin1String("paired") || event == QLatin1String("pair_done")) {
        const QString name = ev.value(QStringLiteral("name")).toString();
        m_pairJustHappened = true;
        m_pairingActive = false;
        m_pairingRequestName.clear();
        m_pairingCode.clear();
        m_pairingQr.clear();
        m_pairingStatus = name.isEmpty()
            ? QStringLiteral("Geräte sind gekoppelt.")
            : QStringLiteral("Gekoppelt mit %1. Geräte bleiben in Ihrer Zone.").arg(name);
        emit changed();
        setMessage(m_pairingStatus, QStringLiteral("success"));
        return;
    }
    if (event == QLatin1String("pair_declined") || event == QLatin1String("pair_expired") ||
        event == QLatin1String("pair_lost")) {
        m_pairingActive = false;
        m_pairingRequestName.clear();
        if (event == QLatin1String("pair_declined"))
            m_pairingStatus = QStringLiteral("Kopplung abgelehnt.");
        else if (event == QLatin1String("pair_expired"))
            m_pairingStatus = QStringLiteral("Der Code ist abgelaufen. Erzeugen Sie einen neuen.");
        else
            m_pairingStatus = QStringLiteral("Verbindung zum anderen Gerät verloren.");
        emit changed();
        return;
    }
    if (event == QLatin1String("job_started")) {
        const QString id = ev.value(QStringLiteral("job")).toString();
        if (id.isEmpty()) return;
        const QJsonObject info = ev.value(QStringLiteral("info")).toObject();
        QVariantMap job;
        job.insert(QStringLiteral("id"), id);
        job.insert(QStringLiteral("protocol"), QStringLiteral("wireweave"));
        job.insert(QStringLiteral("to"), info.value(QStringLiteral("to")).toString());
        job.insert(QStringLiteral("items"), info.value(QStringLiteral("items")).toVariant().toList());
        job.insert(QStringLiteral("state"), QStringLiteral("waiting"));
        job.insert(QStringLiteral("via"), ev.value(QStringLiteral("via")).toString(
            info.value(QStringLiteral("via")).toString()));
        m_wireJobs.insert(id, job);
        rebuildJobs();
        return;
    }
    if (event == QLatin1String("progress")) {
        const QString id = ev.value(QStringLiteral("job")).toString();
        if (id.isEmpty()) return;
        const double done = ev.value(QStringLiteral("done")).toDouble();
        const double size = ev.value(QStringLiteral("size")).toDouble();
        m_progress.insert(id, QVariantMap{
            {QStringLiteral("done"), done},
            {QStringLiteral("size"), size},
            {QStringLiteral("text"), QStringLiteral("%1 / %2")
                .arg(formatSize(static_cast<qint64>(done)),
                     formatSize(static_cast<qint64>(size)))},
        });
        if (m_wireJobs.contains(id)) {
            QVariantMap job = m_wireJobs.value(id);
            if (job.value(QStringLiteral("state")).toString() == QLatin1String("waiting"))
                job.insert(QStringLiteral("state"), QStringLiteral("running"));
            m_wireJobs.insert(id, job);
        }
        rebuildJobs();
        return;
    }
    if (event == QLatin1String("job_done") || event == QLatin1String("job_failed") ||
        event == QLatin1String("job_cancelled")) {
        const QString id = ev.value(QStringLiteral("job")).toString();
        if (m_wireJobs.contains(id)) {
            QVariantMap job = m_wireJobs.value(id);
            if (event == QLatin1String("job_done")) job.insert(QStringLiteral("state"), QStringLiteral("done"));
            else if (event == QLatin1String("job_failed")) {
                job.insert(QStringLiteral("state"), QStringLiteral("failed"));
                job.insert(QStringLiteral("error"), ev.value(QStringLiteral("error")).toString());
            } else job.insert(QStringLiteral("state"), QStringLiteral("cancelled"));
            m_wireJobs.insert(id, job);
            rebuildJobs();
        }
        if (event == QLatin1String("job_done"))
            setMessage(QStringLiteral("Übertragung abgeschlossen."), QStringLiteral("success"));
        else if (event == QLatin1String("job_failed"))
            setMessage(ev.value(QStringLiteral("error")).toString(QStringLiteral("Übertragung fehlgeschlagen.")),
                       QStringLiteral("error"));
        return;
    }
    if (event == QLatin1String("message")) {
        setMessage(ev.value(QStringLiteral("text")).toString(), QStringLiteral("info"));
        return;
    }
    if (event == QLatin1String("error")) {
        setMessage(ev.value(QStringLiteral("message")).toString(), QStringLiteral("warning"));
        return;
    }
}

void ShareController::handleWireState(const QJsonObject& ev) {
    m_wireNetwork = ev.value(QStringLiteral("network")).toString(QStringLiteral("checking"));
    const QJsonObject transport = ev.value(QStringLiteral("transport")).toObject();
    if (!transport.isEmpty()) {
        QJsonArray relays = transport.value(QStringLiteral("relays")).toArray();
        int connected = 0;
        for (const QJsonValue& value : relays) {
            if (value.toObject().value(QStringLiteral("status")).toString() == QLatin1String("connected"))
                ++connected;
        }
        m_wireRelayTotal = relays.size();
        m_wireRelayConnected = connected;
        m_wireConnected = connected > 0;
    }
    QHash<QString, QVariantMap> byPubkey;
    auto collect = [&byPubkey](const QJsonArray& list, bool member) {
        for (const QJsonValue& value : list) {
            const QJsonObject item = value.toObject();
            const QString pubkey = item.value(QStringLiteral("pubkey")).toString();
            if (pubkey.isEmpty()) continue;
            QVariantMap entry = byPubkey.value(pubkey);
            entry.insert(QStringLiteral("pubkey"), pubkey);
            entry.insert(QStringLiteral("name"), item.value(QStringLiteral("name")).toString(pubkey.left(8)));
            entry.insert(QStringLiteral("reach"), item.value(QStringLiteral("reach")).toString(QStringLiteral("offline")));
            entry.insert(QStringLiteral("online"), item.value(QStringLiteral("online")).toBool(false));
            entry.insert(QStringLiteral("lan"), item.value(QStringLiteral("lan")).toBool(false));
            if (item.contains(QStringLiteral("rtt"))) entry.insert(QStringLiteral("rtt"), item.value(QStringLiteral("rtt")));
            entry.insert(QStringLiteral("paired"), entry.value(QStringLiteral("paired")).toBool() || member);
            byPubkey.insert(pubkey, entry);
        }
    };
    collect(ev.value(QStringLiteral("members")).toArray(), true);
    collect(ev.value(QStringLiteral("nearby")).toArray(), false);

    m_wireDevices.clear();
    m_wirePeers = 0;
    for (auto it = byPubkey.cbegin(); it != byPubkey.cend(); ++it) {
        const QVariantMap entry = it.value();
        const bool online = entry.value(QStringLiteral("online")).toBool();
        const QString reach = entry.value(QStringLiteral("reach")).toString();
        if (online) ++m_wirePeers;
        QString status;
        if (!online) status = QStringLiteral("Offline");
        else if (reach == QLatin1String("relay")) status = QStringLiteral("Nur über Relay erreichbar");
        else if (entry.value(QStringLiteral("lan")).toBool()) status = QStringLiteral("Im lokalen Netzwerk");
        else status = QStringLiteral("Direkt über Internet");
        QVariantMap device;
        device.insert(QStringLiteral("key"), QStringLiteral("wire:") + it.key());
        device.insert(QStringLiteral("wirePubkey"), it.key());
        device.insert(QStringLiteral("name"), entry.value(QStringLiteral("name")));
        device.insert(QStringLiteral("type"), QStringLiteral("Gerät"));
        device.insert(QStringLiteral("badges"), QVariantList{QStringLiteral("FinnShare P2P")});
        device.insert(QStringLiteral("reach"), reach);
        device.insert(QStringLiteral("statusText"), status);
        device.insert(QStringLiteral("online"), online);
        device.insert(QStringLiteral("paired"), entry.value(QStringLiteral("paired")).toBool());
        device.insert(QStringLiteral("source"), QStringLiteral("wire"));
        m_wireDevices.append(device);
    }
    rebuildDevices();
    writeWireStatus();

    if (!m_pairedLoaded) return;
    for (auto it = byPubkey.cbegin(); it != byPubkey.cend(); ++it) {
        const QVariantMap entry = it.value();
        if (!entry.value(QStringLiteral("paired")).toBool()) continue;
        const QString pubkey = it.key();
        const QString name = entry.value(QStringLiteral("name")).toString();
        bool inDaemon = false;
        for (const QJsonValue& value : m_pairedDevices) {
            if (value.toObject().value(QStringLiteral("id")).toString() == pubkey) {
                inDaemon = true;
                break;
            }
        }
        if (inDaemon) continue;
        if (m_migrateWireMembers || m_pairJustHappened) {
            persistPaired(pubkey, name);
        } else if (m_wire) {
            m_wire->revokeMember(pubkey);
        }
    }
    m_migrateWireMembers = false;
    m_pairJustHappened = false;
}

void ShareController::syncPairedFromDaemon() {
    if (m_pairedInFlight) return;
    m_pairedInFlight = true;
    api(QStringLiteral("GET"), QStringLiteral("/api/paired"), {}, [this](bool ok, int, const QByteArray& body, const QByteArray&) {
        m_pairedInFlight = false;
        if (!ok) return;
        m_pairedDevices = QJsonDocument::fromJson(body).array();
        m_pairedLoaded = true;
        emit changed();
    });
}

void ShareController::persistPaired(const QString& pubkey, const QString& name) {
    QJsonObject body{
        {QStringLiteral("id"), pubkey},
        {QStringLiteral("name"), name.isEmpty() ? pubkey.left(8) : name},
        {QStringLiteral("fingerprint"), QStringLiteral("nostr:") + pubkey},
        {QStringLiteral("protocol"), QStringLiteral("wireweave")},
    };
    api(QStringLiteral("POST"), QStringLiteral("/api/paired"), body, [this](bool ok, int, const QByteArray& body, const QByteArray&) {
        if (!ok) return;
        const QJsonObject device = QJsonDocument::fromJson(body).object()
                                       .value(QStringLiteral("device")).toObject();
        bool exists = false;
        for (const QJsonValue& value : m_pairedDevices) {
            if (value.toObject().value(QStringLiteral("id")) == device.value(QStringLiteral("id"))) exists = true;
        }
        if (!exists && !device.isEmpty()) m_pairedDevices.append(device);
        emit changed();
    });
}

void ShareController::startWirePairing() {
    if (!m_wire || !m_wire->isReady()) {
        setMessage(QStringLiteral("Der Internet-P2P-Transport ist noch nicht bereit."),
                   QStringLiteral("warning"));
        return;
    }
    m_pairingCode = QString::number(100000 + QRandomGenerator::global()->bounded(900000));
    m_pairingRole = QStringLiteral("host");
    m_pairingActive = true;
    m_pairingRequestName.clear();
    m_pairingStatus = QStringLiteral("Code auf dem anderen Gerät eingeben.");
    emit changed();
    m_wire->openPairing(m_pairingCode, QStringLiteral("host"));
    m_wire->requestQr(m_pairingCode);
}

void ShareController::joinWirePairing(const QString& code) {
    const QString cleaned = code.trimmed();
    if (!m_wire || !m_wire->isReady()) {
        setMessage(QStringLiteral("Der Internet-P2P-Transport ist noch nicht bereit."),
                   QStringLiteral("warning"));
        return;
    }
    if (cleaned.size() != 6 || !std::all_of(cleaned.begin(), cleaned.end(), [](QChar c) { return c.isDigit(); })) {
        setMessage(QStringLiteral("Bitte den 6-stelligen Code des anderen Geräts eingeben."),
                   QStringLiteral("warning"));
        return;
    }
    m_pairingCode = cleaned;
    m_pairingRole = QStringLiteral("joiner");
    m_pairingActive = true;
    m_pairingRequestName.clear();
    m_pairingStatus = QStringLiteral("Verbinde…");
    m_pairingQr.clear();
    emit changed();
    m_wire->openPairing(cleaned, QStringLiteral("joiner"));
}

void ShareController::answerWirePairing(bool accept) {
    if (!m_wire) return;
    m_pairingStatus = accept ? QStringLiteral("Kopplung wird bestätigt…")
                             : QStringLiteral("Kopplung abgelehnt.");
    m_pairingRequestName.clear();
    emit changed();
    m_wire->answerPair(accept);
}

void ShareController::cancelWirePairing() {
    if (m_wire) m_wire->closePairing();
    m_pairingActive = false;
    m_pairingCode.clear();
    m_pairingQr.clear();
    m_pairingRequestName.clear();
    m_pairingStatus.clear();
    emit changed();
}

void ShareController::revokePaired(const QString& pubkey) {
    if (pubkey.isEmpty()) return;
    api(QStringLiteral("DELETE"), QStringLiteral("/api/paired/")
        + QString::fromLatin1(QUrl::toPercentEncoding(pubkey)), {},
        [this, pubkey](bool ok, int, const QByteArray&, const QByteArray& err) {
            if (!ok) {
                setMessage(QString::fromUtf8(err).trimmed(), QStringLiteral("warning"));
                return;
            }
            for (int i = m_pairedDevices.size() - 1; i >= 0; --i) {
                if (m_pairedDevices.at(i).toObject().value(QStringLiteral("id")).toString() == pubkey)
                    m_pairedDevices.removeAt(i);
            }
            if (m_wire) m_wire->revokeMember(pubkey);
            emit changed();
            setMessage(QStringLiteral("Gerät entfernt."), QStringLiteral("success"));
        });
}

void ShareController::answerWireOffer(const QString& id, bool accept, const QVariantList& fileIds) {
    QStringList ids;
    for (const QVariant& value : fileIds) ids.append(value.toString());
    if (m_wire) m_wire->answerOffer(id, accept, ids);
    m_wireOffers.remove(id);
    rebuildOffers();
}

void ShareController::pollFast() {
    if (!m_started) return;
    if (!m_offersInFlight) {
        m_offersInFlight = true;
        api(QStringLiteral("GET"), QStringLiteral("/api/offers"), {}, [this](bool ok, int, const QByteArray& body, const QByteArray&) {
            m_offersInFlight = false;
            if (!ok) return;
            m_offersLoaded = true;
            const QJsonArray offers = QJsonDocument::fromJson(body).array();
            QHash<QString, QVariantMap> fresh;
            for (const QJsonValue& value : offers) {
                const QJsonObject offer = value.toObject();
                const QString id = offer.value(QStringLiteral("id")).toString();
                QVariantList files;
                for (const QJsonValue& fv : offer.value(QStringLiteral("files")).toArray()) {
                    const QJsonObject f = fv.toObject();
                    const double size = f.value(QStringLiteral("size")).toDouble();
                    files.append(QVariantMap{
                        {QStringLiteral("id"), f.value(QStringLiteral("id")).toString()},
                        {QStringLiteral("name"), f.value(QStringLiteral("name")).toString()},
                        {QStringLiteral("size"), size},
                        {QStringLiteral("sizeText"), f.value(QStringLiteral("size")).isNull()
                            ? QStringLiteral("Größe unbekannt") : formatSize(static_cast<qint64>(size))},
                    });
                }
                const double total = offer.value(QStringLiteral("total_size")).toDouble();
                QVariantMap item;
                item.insert(QStringLiteral("id"), id);
                item.insert(QStringLiteral("source"), QStringLiteral("daemon"));
                item.insert(QStringLiteral("from"), offer.value(QStringLiteral("from")).toString(QStringLiteral("Unbekannt")));
                item.insert(QStringLiteral("protocol"), offer.value(QStringLiteral("protocol")).toString());
                item.insert(QStringLiteral("protocolLabel"), protocolLabel(offer.value(QStringLiteral("protocol")).toString()));
                item.insert(QStringLiteral("files"), files);
                item.insert(QStringLiteral("offered"), offer.value(QStringLiteral("offered")).toInt(files.size()));
                item.insert(QStringLiteral("totalSize"), total);
                item.insert(QStringLiteral("totalSizeText"), formatSize(static_cast<qint64>(total)));
                item.insert(QStringLiteral("partialAllowed"),
                            offer.value(QStringLiteral("partial")).toString() != QLatin1String("none"));
                item.insert(QStringLiteral("pinProtected"), !offer.value(QStringLiteral("pin")).isNull());
                fresh.insert(id, item);
            }
            if (fresh != m_daemonOffers) {
                m_daemonOffers = fresh;
                rebuildOffers();
            }
        });
    }
    if (!m_jobsInFlight) {
        m_jobsInFlight = true;
        api(QStringLiteral("GET"), QStringLiteral("/api/jobs"), {}, [this](bool ok, int, const QByteArray& body, const QByteArray&) {
            m_jobsInFlight = false;
            if (!ok) return;
            bool changedJobs = false;
            for (const QJsonValue& value : QJsonDocument::fromJson(body).array()) {
                const QJsonObject job = value.toObject();
                const QString id = job.value(QStringLiteral("id")).toString();
                if (id.isEmpty()) continue;
                QVariantMap info;
                info.insert(QStringLiteral("id"), id);
                info.insert(QStringLiteral("protocol"), job.value(QStringLiteral("protocol")).toString());
                info.insert(QStringLiteral("to"), job.value(QStringLiteral("to")).toString());
                info.insert(QStringLiteral("items"), job.value(QStringLiteral("items")).toVariant().toList());
                info.insert(QStringLiteral("state"), job.value(QStringLiteral("state")).toString());
                const QVariantMap existing = m_daemonJobs.value(id);
                if (existing != info) {
                    m_daemonJobs.insert(id, info);
                    changedJobs = true;
                }
            }
            if (changedJobs) rebuildJobs();
        });
    }
    if (!m_historyInFlight) {
        m_historyInFlight = true;
        const QString path = QStringLiteral("/api/history?since=%1").arg(m_historySeq);
        api(QStringLiteral("GET"), path, {}, [this](bool ok, int, const QByteArray& body, const QByteArray&) {
            m_historyInFlight = false;
            if (!ok) return;
            const QJsonArray events = QJsonDocument::fromJson(body).array();
            if (!m_historyInitialized) {
                m_historyInitialized = true;
                for (const QJsonValue& value : events) {
                    const int seq = value.toObject().value(QStringLiteral("seq")).toInt(-1);
                    if (seq > m_historySeq) m_historySeq = seq;
                }
                return;
            }
            processHistory(events);
        });
    }
}

void ShareController::processHistory(const QJsonArray& events) {
    if (events.isEmpty()) return;
    bool jobsChanged = false;
    for (const QJsonValue& value : events) {
        const QJsonObject ev = value.toObject();
        const int seq = ev.value(QStringLiteral("seq")).toInt(-1);
        if (seq > m_historySeq) m_historySeq = seq;
        const QString event = ev.value(QStringLiteral("event")).toString();
        if (event == QLatin1String("progress")) {
            const QString job = ev.value(QStringLiteral("job")).toString();
            if (job.isEmpty()) continue;
            const double done = ev.value(QStringLiteral("done")).toDouble();
            const double size = ev.value(QStringLiteral("size")).toDouble();
            m_progress.insert(job, QVariantMap{
                {QStringLiteral("done"), done},
                {QStringLiteral("size"), size},
                {QStringLiteral("text"), QStringLiteral("%1 / %2")
                    .arg(formatSize(static_cast<qint64>(done)),
                         formatSize(static_cast<qint64>(size)))},
            });
            jobsChanged = true;
        } else if (event == QLatin1String("job_done") ||
                   event == QLatin1String("job_failed") ||
                   event == QLatin1String("job_cancelled")) {
            const QString job = ev.value(QStringLiteral("job")).toString();
            if (job.isEmpty()) continue;
            if (m_daemonJobs.contains(job)) {
                QVariantMap info = m_daemonJobs.value(job);
                if (event == QLatin1String("job_done")) info.insert(QStringLiteral("state"), QStringLiteral("done"));
                else if (event == QLatin1String("job_failed")) {
                    info.insert(QStringLiteral("state"), QStringLiteral("failed"));
                    info.insert(QStringLiteral("error"), ev.value(QStringLiteral("error")).toString());
                } else info.insert(QStringLiteral("state"), QStringLiteral("cancelled"));
                m_daemonJobs.insert(job, info);
                jobsChanged = true;
            }
            if (!m_qrSendJob.isEmpty() && job == m_qrSendJob) {
                m_qrSendActive = false;
                m_qrSendImage.clear();
                m_qrSendJob.clear();
                emit changed();
            }
            const QJsonObject info = ev.value(QStringLiteral("info")).toObject();
            if (event == QLatin1String("job_done")) {
                const QString to = info.value(QStringLiteral("to")).toString();
                setMessage(to.isEmpty() ? QStringLiteral("Übertragung abgeschlossen.")
                                        : QStringLiteral("An %1 gesendet.").arg(to),
                           QStringLiteral("success"));
            } else if (event == QLatin1String("job_failed")) {
                setMessage(ev.value(QStringLiteral("error")).toString(QStringLiteral("Übertragung fehlgeschlagen.")),
                           QStringLiteral("error"));
            }
        } else if (event == QLatin1String("qr")) {
            const QString svg = ev.value(QStringLiteral("svg")).toString();
            if (!svg.isEmpty()) {
                m_qrSendImage = QStringLiteral("data:image/svg+xml;base64,")
                    + QString::fromLatin1(svg.toUtf8().toBase64());
                m_qrSendActive = true;
                setMessage(QStringLiteral("QR-Code scannen oder Kamera des Geräts öffnen."),
                           QStringLiteral("info"));
                emit changed();
            }
        } else if (event == QLatin1String("qr_scanned")) {
            setMessage(QStringLiteral("Gerät hat den QR-Code gescannt."), QStringLiteral("info"));
        } else if (event == QLatin1String("job_started")) {
            const QString job = ev.value(QStringLiteral("job")).toString();
            if (!job.isEmpty() && !m_daemonJobs.contains(job) && !m_wireJobs.contains(job)) {
                const QJsonObject info = ev.value(QStringLiteral("info")).toObject();
                QVariantMap map;
                map.insert(QStringLiteral("id"), job);
                map.insert(QStringLiteral("source"), QStringLiteral("daemon"));
                map.insert(QStringLiteral("protocol"), info.value(QStringLiteral("protocol")).toString());
                map.insert(QStringLiteral("to"), info.value(QStringLiteral("to")).toString());
                map.insert(QStringLiteral("items"), info.value(QStringLiteral("items")).toVariant().toList());
                map.insert(QStringLiteral("state"), QStringLiteral("running"));
                m_daemonJobs.insert(job, map);
                jobsChanged = true;
            }
        } else if (event == QLatin1String("file_received")) {
            const QString file = ev.value(QStringLiteral("file")).toString();
            setMessage(QStringLiteral("%1 empfangen.").arg(file.isEmpty() ? QStringLiteral("Datei") : file),
                       QStringLiteral("success"));
        } else if (event == QLatin1String("offer_rejected")) {
            const QString reason = ev.value(QStringLiteral("reason")).toString();
            if (!reason.isEmpty()) setMessage(QStringLiteral("Angebot abgelehnt: %1").arg(reason),
                                              QStringLiteral("info"));
        } else if (event == QLatin1String("settings_changed")) {
            refresh();
        }
    }
    if (jobsChanged) rebuildJobs();
    if (m_backgroundNotice && !activeTransfers() && m_offers.isEmpty()) {
        emit closeAfterBackgroundWork();
    }
}

void ShareController::pollSlow() {
    if (!m_started) return;
    if (!m_settingsInFlight) {
        m_settingsInFlight = true;
        api(QStringLiteral("GET"), QStringLiteral("/api/settings"), {}, [this](bool ok, int, const QByteArray& body, const QByteArray&) {
            m_settingsInFlight = false;
            if (!ok) return;
            updateSettings(QJsonDocument::fromJson(body).object());
            emit changed();
        });
    }
    if (!m_statusInFlight) {
        m_statusInFlight = true;
        api(QStringLiteral("GET"), QStringLiteral("/api/status"), {}, [this](bool ok, int, const QByteArray& body, const QByteArray&) {
            m_statusInFlight = false;
            if (!ok) return;
            const QJsonObject root = QJsonDocument::fromJson(body).object();
            if (!m_alias.isEmpty()) emit changed();
            Q_UNUSED(root);
        });
    }
    if (!m_discovering) refreshDevices(false);
    syncPairedFromDaemon();
    if (m_mode == QLatin1String("airplay")) refreshAirPlayStatus();
    writeWireStatus();
}

void ShareController::refreshAirPlay() {
    if (m_airPlayBusy) return;
    m_airPlayBusy = true;
    m_airPlayError.clear();
    emit changed();
    api(QStringLiteral("GET"), QStringLiteral("/api/airplay?timeout=3"), {}, [this](bool ok, int, const QByteArray& body, const QByteArray& err) {
        if (!ok) {
            setAirPlayError(QString::fromUtf8(err).trimmed());
        } else {
            QVariantList list;
            for (const QJsonValue& value : QJsonDocument::fromJson(body).array()) {
                const QJsonObject item = value.toObject();
                QVariantMap receiver;
                receiver.insert(QStringLiteral("name"), item.value(QStringLiteral("name")).toString());
                receiver.insert(QStringLiteral("ip"), item.value(QStringLiteral("ip")).toString());
                receiver.insert(QStringLiteral("screen"), item.value(QStringLiteral("screen")).toVariant());
                receiver.insert(QStringLiteral("audio"), item.value(QStringLiteral("audio")).toVariant());
                receiver.insert(QStringLiteral("model"), item.value(QStringLiteral("model")).toString());
                list.append(receiver);
            }
            m_airPlayReceivers = list;
        }
        refreshAirPlayStatus(true);
    }, 8000);
}

void ShareController::refreshAirPlayStatus(bool fromScan) {
    if (!fromScan && m_airPlayBusy) return;
    m_airPlayBusy = true;
    api(QStringLiteral("GET"), QStringLiteral("/api/airplay/senders"), {}, [this](bool ok, int, const QByteArray& body, const QByteArray& err) {
        m_airPlayBusy = false;
        if (!ok) {
            setAirPlayError(QString::fromUtf8(err).trimmed());
            emit changed();
            return;
        }
        const QJsonObject root = QJsonDocument::fromJson(body).object();
        const QJsonObject sender = root.value(QStringLiteral("sender")).toObject();
        const QJsonObject engines = sender.value(QStringLiteral("engines")).toObject();
        m_airPlayMirror = engines.value(QStringLiteral("doubletake")).toObject()
                              .value(QStringLiteral("available")).toBool(false);
        m_airPlayRaop = engines.value(QStringLiteral("raop")).toObject()
                            .value(QStringLiteral("available")).toBool(false);
        const QJsonObject receiver = root.value(QStringLiteral("receiver")).toObject();
        const QJsonObject receiverEngines = receiver.value(QStringLiteral("engines")).toObject();
        m_airPlayReceiverMirror = receiverEngines.value(QStringLiteral("mirror")).toObject()
                                      .value(QStringLiteral("available")).toBool(false);
        m_airPlayReceiverAudio = receiverEngines.value(QStringLiteral("audio")).toObject()
                                     .value(QStringLiteral("available")).toBool(false);
        const QJsonObject active = receiver.value(QStringLiteral("active")).toObject();
        m_airPlayReceiverActive = active.isEmpty()
            ? QString() : active.value(QStringLiteral("profile")).toString();
        const QJsonObject mirror = root.value(QStringLiteral("mirror")).toObject();
        QVariantList mirrorDevices;
        for (const QJsonValue& value : mirror.value(QStringLiteral("devices")).toArray()) {
            const QJsonObject item = value.toObject();
            mirrorDevices.append(QVariantMap{
                {QStringLiteral("name"), item.value(QStringLiteral("name")).toString()},
                {QStringLiteral("ip"), item.value(QStringLiteral("ip")).toString()},
                {QStringLiteral("port"), item.value(QStringLiteral("port")).toInt()},
                {QStringLiteral("model"), item.value(QStringLiteral("model")).toString()},
            });
        }
        m_airPlayMirrorDevices = mirrorDevices;
        QVariantList streams;
        for (const QJsonValue& value : mirror.value(QStringLiteral("streams")).toArray()) {
            const QJsonObject item = value.toObject();
            streams.append(QVariantMap{
                {QStringLiteral("device"), item.value(QStringLiteral("device")).toString()},
                {QStringLiteral("device_ip"), item.value(QStringLiteral("device_ip")).toString()},
                {QStringLiteral("state"), item.value(QStringLiteral("state")).toString()},
            });
        }
        m_airPlayStreams = streams;
        const QJsonObject speakers = root.value(QStringLiteral("speakers")).toObject();
        m_airPlayRaop = speakers.value(QStringLiteral("available")).toBool(m_airPlayRaop);
        QVariantList sinks;
        for (const QJsonValue& value : speakers.value(QStringLiteral("sinks")).toArray()) {
            const QJsonObject item = value.toObject();
            sinks.append(QVariantMap{
                {QStringLiteral("id"), item.value(QStringLiteral("id")).toInt()},
                {QStringLiteral("name"), item.value(QStringLiteral("name")).toString()},
                {QStringLiteral("node"), item.value(QStringLiteral("node")).toString()},
            });
        }
        m_airPlaySpeakers = sinks;
        m_airPlayDefaultSpeaker = speakers.value(QStringLiteral("default")).toString();
        const QString mirrorError = mirror.value(QStringLiteral("error")).toString();
        if (!mirrorError.isEmpty()) m_airPlayError = mirrorError;
        emit changed();
    });
}

void ShareController::setAirPlayError(const QString& error) {
    m_airPlayError = error;
    emit changed();
}

void ShareController::airPlayMirrorConnect(const QString& ip, int port, const QString& pin) {
    if (m_airPlayBusy) return;
    m_airPlayBusy = true;
    emit changed();
    QJsonObject body{{QStringLiteral("action"), QStringLiteral("connect")},
                     {QStringLiteral("ip"), ip}};
    if (port > 0) body.insert(QStringLiteral("port"), port);
    if (!pin.trimmed().isEmpty()) body.insert(QStringLiteral("pin"), pin.trimmed());
    api(QStringLiteral("POST"), QStringLiteral("/api/airplay/mirror"), body, [this](bool ok, int, const QByteArray&, const QByteArray& err) {
        m_airPlayBusy = false;
        if (!ok) setAirPlayError(QString::fromUtf8(err).trimmed());
        else setMessage(QStringLiteral("AirPlay-Spiegelung wird verbunden…"), QStringLiteral("info"));
        refreshAirPlayStatus();
    });
}

void ShareController::airPlayMirrorDisconnect(const QString& ip) {
    if (m_airPlayBusy) return;
    m_airPlayBusy = true;
    emit changed();
    QJsonObject body{{QStringLiteral("action"), QStringLiteral("disconnect")}};
    if (!ip.isEmpty()) body.insert(QStringLiteral("ip"), ip);
    api(QStringLiteral("POST"), QStringLiteral("/api/airplay/mirror"), body, [this](bool ok, int, const QByteArray&, const QByteArray& err) {
        m_airPlayBusy = false;
        if (!ok) setAirPlayError(QString::fromUtf8(err).trimmed());
        else setMessage(QStringLiteral("AirPlay-Spiegelung beendet."), QStringLiteral("success"));
        refreshAirPlayStatus();
    });
}

void ShareController::airPlaySpeakersPlay(int id) {
    if (m_airPlayBusy) return;
    m_airPlayBusy = true;
    emit changed();
    api(QStringLiteral("POST"), QStringLiteral("/api/airplay/speakers"),
        QJsonObject{{QStringLiteral("action"), QStringLiteral("play")}, {QStringLiteral("id"), id}},
        [this](bool ok, int, const QByteArray&, const QByteArray& err) {
            m_airPlayBusy = false;
            if (!ok) setAirPlayError(QString::fromUtf8(err).trimmed());
            else setMessage(QStringLiteral("Audioausgabe auf AirPlay-Lautsprecher umgestellt."),
                            QStringLiteral("success"));
            refreshAirPlayStatus();
        });
}

void ShareController::airPlaySpeakersPc() {
    if (m_airPlayBusy) return;
    m_airPlayBusy = true;
    emit changed();
    api(QStringLiteral("POST"), QStringLiteral("/api/airplay/speakers"),
        QJsonObject{{QStringLiteral("action"), QStringLiteral("pc")}},
        [this](bool ok, int, const QByteArray&, const QByteArray& err) {
            m_airPlayBusy = false;
            if (!ok) setAirPlayError(QString::fromUtf8(err).trimmed());
            else setMessage(QStringLiteral("Audioausgabe auf diesen PC zurückgestellt."),
                            QStringLiteral("success"));
            refreshAirPlayStatus();
        });
}

void ShareController::airPlayReceiverStart(const QString& profile) {
    if (m_airPlayBusy) return;
    m_airPlayBusy = true;
    emit changed();
    api(QStringLiteral("POST"), QStringLiteral("/api/airplay/receiver"),
        QJsonObject{{QStringLiteral("action"), QStringLiteral("start")},
                    {QStringLiteral("profile"), profile}},
        [this](bool ok, int, const QByteArray&, const QByteArray& err) {
            m_airPlayBusy = false;
            if (!ok) setAirPlayError(QString::fromUtf8(err).trimmed());
            else setMessage(QStringLiteral("AirPlay-Empfänger gestartet."), QStringLiteral("success"));
            refreshAirPlayStatus();
        });
}

void ShareController::airPlayReceiverStop() {
    if (m_airPlayBusy) return;
    m_airPlayBusy = true;
    emit changed();
    api(QStringLiteral("POST"), QStringLiteral("/api/airplay/receiver"),
        QJsonObject{{QStringLiteral("action"), QStringLiteral("stop")}},
        [this](bool ok, int, const QByteArray&, const QByteArray& err) {
            m_airPlayBusy = false;
            if (!ok) setAirPlayError(QString::fromUtf8(err).trimmed());
            else setMessage(QStringLiteral("AirPlay-Empfänger gestoppt."), QStringLiteral("success"));
            refreshAirPlayStatus();
        });
}

void ShareController::shareViaBrowser() {
    if (m_files.isEmpty()) {
        setMessage(QStringLiteral("Zuerst Dateien auswählen."), QStringLiteral("warning"));
        return;
    }
    QJsonArray paths;
    for (const QVariant& value : m_files) paths.append(value.toMap().value(QStringLiteral("path")).toString());
    api(QStringLiteral("POST"), QStringLiteral("/api/share"),
        QJsonObject{{QStringLiteral("paths"), paths}}, [this](bool ok, int, const QByteArray& body, const QByteArray& err) {
            if (!ok) {
                setMessage(QString::fromUtf8(err).trimmed(), QStringLiteral("warning"));
                return;
            }
            const QJsonObject root = QJsonDocument::fromJson(body).object();
            m_browserShare.clear();
            m_browserShare.insert(QStringLiteral("url"), root.value(QStringLiteral("url")).toString());
            m_browserShare.insert(QStringLiteral("pin"), root.value(QStringLiteral("pin")).toString());
            m_browserShare.insert(QStringLiteral("svg"), root.value(QStringLiteral("svg")).toString());
            emit changed();
        });
}

void ShareController::stopBrowserShare() {
    api(QStringLiteral("DELETE"), QStringLiteral("/api/share"), {}, [this](bool ok, int, const QByteArray&, const QByteArray&) {
        m_browserShare.clear();
        emit changed();
        Q_UNUSED(ok);
    });
}

void ShareController::sendViaQuickShareQr() {
    if (m_files.isEmpty()) {
        setMessage(QStringLiteral("Zuerst Dateien auswählen."), QStringLiteral("warning"));
        return;
    }
    QJsonArray paths;
    for (const QVariant& value : m_files) {
        if (value.toMap().value(QStringLiteral("isDir")).toBool()) {
            setMessage(QStringLiteral("Für Quick Share QR bitte Dateien statt Ordner auswählen."),
                       QStringLiteral("warning"));
            return;
        }
        paths.append(value.toMap().value(QStringLiteral("path")).toString());
    }
    m_qrSendActive = true;
    m_qrSendImage.clear();
    emit changed();
    const QJsonObject body{
        {QStringLiteral("target"), QJsonObject{{QStringLiteral("qr"), true}}},
        {QStringLiteral("paths"), paths},
    };
    api(QStringLiteral("POST"), QStringLiteral("/api/send"), body,
        [this](bool ok, int, const QByteArray& response, const QByteArray& err) {
            if (!ok) {
                m_qrSendActive = false;
                setMessage(QString::fromUtf8(err).trimmed(), QStringLiteral("error"));
                emit changed();
                return;
            }
            const QJsonValue jobValue = QJsonDocument::fromJson(response).object()
                                            .value(QStringLiteral("job"));
            m_qrSendJob = jobValue.isString()
                ? jobValue.toString()
                : jobValue.toObject().value(QStringLiteral("id")).toString();
            QVariantMap info;
            info.insert(QStringLiteral("id"), m_qrSendJob);
            info.insert(QStringLiteral("source"), QStringLiteral("daemon"));
            info.insert(QStringLiteral("protocol"), QStringLiteral("quickshare"));
            info.insert(QStringLiteral("to"), QStringLiteral("QR"));
            QStringList items;
            for (const QVariant& value : m_files)
                items.append(value.toMap().value(QStringLiteral("name")).toString());
            info.insert(QStringLiteral("items"), items);
            info.insert(QStringLiteral("state"), QStringLiteral("running"));
            if (!m_qrSendJob.isEmpty()) m_daemonJobs.insert(m_qrSendJob, info);
            rebuildJobs();
            emit changed();
        });
}

void ShareController::cancelQuickShareQr() {
    if (!m_qrSendJob.isEmpty()) cancelJob(m_qrSendJob);
    m_qrSendJob.clear();
    m_qrSendActive = false;
    m_qrSendImage.clear();
    emit changed();
}

void ShareController::openWebUi() {
    QProcess* proc = new QProcess(this);
    connect(proc, &QProcess::finished, this, [this, proc](int code, QProcess::ExitStatus) {
        const QString url = QString::fromUtf8(proc->readAllStandardOutput()).trimmed();
        proc->deleteLater();
        if (code == 0 && !url.isEmpty()) {
            QDesktopServices::openUrl(QUrl(url));
        } else {
            setMessage(QStringLiteral("Weboberfläche konnte nicht geöffnet werden."), QStringLiteral("warning"));
        }
    });
    proc->start(QStringLiteral("finnshare"), {QStringLiteral("ui")});
}

void ShareController::openSettings() {
    // The MIT settings app accepts --page finnshare through a process boundary.
    if (!QProcess::startDetached(QStringLiteral("finn-settings"),
                                 {QStringLiteral("--page"), QStringLiteral("finnshare")})) {
        setMessage(QStringLiteral("FinnOS-Einstellungen konnten nicht geöffnet werden."),
                   QStringLiteral("warning"));
    }
}

void ShareController::setBackgroundNotice(bool shown) {
    if (m_backgroundNotice == shown) return;
    m_backgroundNotice = shown;
    emit changed();
}
