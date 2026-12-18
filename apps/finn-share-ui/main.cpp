// finn-share-ui: native FinnShare glass dialog (GPL-3.0-or-later).
// Visible UI uses FinnUI (MIT); Wireweave runs in a hidden local WebEngine
// transport with a strict QWebChannel contract.

#include "share_controller.hpp"
#include "ui/qml/finn_qml_app.hpp"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QUrl>
#include <QtWebEngineQuick/QtWebEngineQuick>

#include <cstdio>
#include <cstring>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/un.h>
#include <unistd.h>

namespace {
QString uiSocketPath() {
    const QString explicitSocket = qEnvironmentVariable("FINNSHARE_UI_SOCKET").trimmed();
    if (!explicitSocket.isEmpty()) return explicitSocket;
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR").trimmed();
    const QString base = runtime.isEmpty()
        ? QStringLiteral("/run/user/%1").arg(::getuid())
        : runtime;
    return base + QStringLiteral("/finnshare/ui.sock");
}

// Plain POSIX connect so a second activation exits before starting WebEngine.
bool trySendActivation(const QString& path, const QJsonObject& command) {
    sockaddr_un addr{};
    if (path.toUtf8().size() >= static_cast<int>(sizeof(addr.sun_path))) return false;
    const int fd = ::socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return false;
    timeval timeout{0, 500 * 1000};
    ::setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
    ::setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));
    addr.sun_family = AF_UNIX;
    std::strncpy(addr.sun_path, path.toUtf8().constData(), sizeof(addr.sun_path) - 1);
    if (::connect(fd, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) != 0) {
        ::close(fd);
        return false;
    }
    QByteArray payload = QJsonDocument(command).toJson(QJsonDocument::Compact) + '\n';
    const ssize_t sent = ::write(fd, payload.constData(), static_cast<size_t>(payload.size()));
    char ack[16] = {0};
    if (sent == payload.size()) ::read(fd, ack, sizeof(ack) - 1);
    ::close(fd);
    return sent == payload.size();
}
}  // namespace

int main(int argc, char** argv) {
    QString mode = QStringLiteral("share");
    QStringList paths;
    bool offerOnly = false;
    for (int i = 1; i < argc; ++i) {
        const QString arg = QString::fromLocal8Bit(argv[i]);
        if (arg == QLatin1String("--version")) {
            std::puts("finn-share-ui 0.1.0");
            return 0;
        }
        if (arg == QLatin1String("--offer")) {
            offerOnly = true;
            if (i + 1 < argc && !QString::fromLocal8Bit(argv[i + 1]).startsWith(QLatin1Char('-')))
                ++i;
            continue;
        }
        if (arg.startsWith(QStringLiteral("--offer="))) {
            offerOnly = true;
            continue;
        }
        if (arg == QLatin1String("--mode") || arg == QLatin1String("-m")) {
            if (i + 1 < argc) mode = QString::fromLocal8Bit(argv[++i]).trimmed().toLower();
            continue;
        }
        if (arg.startsWith(QStringLiteral("--mode="))) {
            mode = arg.mid(7).trimmed().toLower();
            continue;
        }
        if (arg == QLatin1String("--share")) {
            mode = QStringLiteral("share");
            continue;
        }
        if (arg == QLatin1String("--airplay")) {
            mode = QStringLiteral("airplay");
            continue;
        }
        if (arg == QLatin1String("--pair-show")) {
            mode = QStringLiteral("pair-show");
            continue;
        }
        if (arg == QLatin1String("--pair-enter")) {
            mode = QStringLiteral("pair-enter");
            continue;
        }
        if (arg.startsWith(QStringLiteral("--width=")) || arg.startsWith(QStringLiteral("--height=")) ||
            arg.startsWith(QStringLiteral("--screenshot")) || arg == QLatin1String("--width") ||
            arg == QLatin1String("--height") || arg == QLatin1String("--form-factor") ||
            arg == QLatin1String("-f") || arg == QLatin1String("--screenshot-delay")) {
            if ((arg == QLatin1String("--width") || arg == QLatin1String("--height") ||
                 arg == QLatin1String("--form-factor") || arg == QLatin1String("-f") ||
                 arg == QLatin1String("--screenshot-delay")) && i + 1 < argc) {
                ++i;
            }
            continue;
        }
        if (!arg.startsWith(QLatin1Char('-'))) {
            paths.append(arg);
        }
    }
    const QString startAction = (mode == QLatin1String("pair-show") || mode == QLatin1String("pair-enter"))
        ? mode : QString();
    if (mode != QLatin1String("airplay")) mode = QStringLiteral("share");

    // One UI process serves Quick Settings, Finn Files, offers and repeated
    // activations: the first instance owns ui.sock, later ones hand over.
    const QString sockPath = uiSocketPath();
    QJsonObject activation;
    if (offerOnly) {
        activation.insert(QStringLiteral("cmd"), QStringLiteral("offer"));
    } else {
        activation.insert(QStringLiteral("cmd"), QStringLiteral("share"));
        activation.insert(QStringLiteral("mode"), startAction.isEmpty() ? mode : startAction);
        QJsonArray pathArray;
        for (const QString& path : paths) pathArray.append(path);
        activation.insert(QStringLiteral("paths"), pathArray);
    }
    if (trySendActivation(sockPath, activation)) return 0;

    QCoreApplication::setAttribute(Qt::AA_ShareOpenGLContexts);
    QtWebEngineQuick::initialize();

    finn::ui::qml::FinnQmlApp app(argc, argv,
                                  QStringLiteral("finn-share-ui"),
                                  QStringLiteral("FinnShare"),
                                  QStringLiteral("0.1.0"));
    // Closing the main glass window must not tear down an offer-only window;
    // QML quits explicitly once background work and offers are finished.
    QGuiApplication::setQuitOnLastWindowClosed(false);
    auto* controller = new ShareController(&app.engine());
    controller->setMode(mode);
    controller->setStartAction(startAction);
    controller->setOfferOnly(offerOnly);
    app.setContextProperty(QStringLiteral("Ctrl"), controller);
    if (!paths.isEmpty()) controller->setInitialPaths(paths);

    QLocalServer server;
    const QString sockDir = QFileInfo(sockPath).absolutePath();
    QDir().mkpath(sockDir);
    QFile::setPermissions(sockDir, QFileDevice::ReadOwner | QFileDevice::WriteOwner |
                                       QFileDevice::ExeOwner);
    QLocalServer::removeServer(sockPath);
    server.setSocketOptions(QLocalServer::UserAccessOption);
    if (server.listen(sockPath)) {
        QFile::setPermissions(sockPath, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        QObject::connect(&server, &QLocalServer::newConnection, &server, [&server, controller]() {
            while (QLocalSocket* sock = server.nextPendingConnection()) {
                QObject::connect(sock, &QLocalSocket::readyRead, sock, [sock, controller]() {
                    QByteArray data = sock->readAll();
                    if (!data.contains('\n')) return;
                    const QJsonObject cmd = QJsonDocument::fromJson(data.trimmed()).object();
                    const QString name = cmd.value(QStringLiteral("cmd")).toString();
                    if (name == QLatin1String("offer")) {
                        controller->refresh();
                    } else {
                        QStringList list;
                        for (const QJsonValue& value : cmd.value(QStringLiteral("paths")).toArray())
                            list.append(value.toString());
                        controller->activateFromExternal(
                            cmd.value(QStringLiteral("mode")).toString(), list);
                    }
                    sock->write("ok\n");
                    sock->flush();
                    sock->disconnectFromServer();
                });
                QObject::connect(sock, &QLocalSocket::disconnected, sock, &QObject::deleteLater);
            }
        });
    }

    if (!app.load(QUrl(QStringLiteral("qrc:/qt/qml/FinnShareUI/ShareWindow.qml")))) {
        std::fprintf(stderr, "finn-share-ui: failed to load ShareWindow.qml\n");
        return 1;
    }
    QObject::connect(&app.guiApp(), &QGuiApplication::aboutToQuit, controller, [controller]() {
        controller->setBackgroundNotice(false);
    });
    QMetaObject::invokeMethod(controller, "start", Qt::QueuedConnection);
    return app.exec();
}
