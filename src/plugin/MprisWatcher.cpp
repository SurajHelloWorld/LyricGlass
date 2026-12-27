// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "MprisWatcher.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QDateTime>
#include <QFileInfo>
#include <QUrl>

namespace lyricglass {

namespace {
const QString kMprisPrefix = QStringLiteral("org.mpris.MediaPlayer2.");
const QString kMprisPath = QStringLiteral("/org/mpris/MediaPlayer2");
const QString kMprisRootIface = QStringLiteral("org.mpris.MediaPlayer2");
const QString kMprisPlayerIface = QStringLiteral("org.mpris.MediaPlayer2.Player");
const QString kPropsIface = QStringLiteral("org.freedesktop.DBus.Properties");

QVariantMap unwrapMap(const QVariant &v) {
    if (v.canConvert<QVariantMap>()) return v.toMap();
    if (v.canConvert<QDBusArgument>()) {
        QVariantMap map;
        v.value<QDBusArgument>() >> map;
        return map;
    }
    return {};
}
} // namespace

MprisWatcher::MprisWatcher(QObject *parent) : QObject(parent) {}

void MprisWatcher::start() {
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return;

    bus.connect(QStringLiteral("org.freedesktop.DBus"),
                QStringLiteral("/org/freedesktop/DBus"),
                QStringLiteral("org.freedesktop.DBus"),
                QStringLiteral("NameOwnerChanged"),
                this,
                SLOT(onNameOwnerChanged(QString,QString,QString)));

    const QStringList names = bus.interface()->registeredServiceNames().value();
    for (const QString &name : names) {
        if (name.startsWith(kMprisPrefix)) registerPlayer(name);
    }
}

void MprisWatcher::onNameOwnerChanged(const QString &name, const QString &oldOwner, const QString &newOwner) {
    if (!name.startsWith(kMprisPrefix)) return;
    if (!oldOwner.isEmpty()) m_ownerToBusName.remove(oldOwner);
    if (!newOwner.isEmpty()) registerPlayer(name, newOwner);
    else unregisterPlayer(name);
}

QString MprisWatcher::resolveBusName(const QString &sender) const {
    if (m_sessions.contains(sender)) return sender;
    return m_ownerToBusName.value(sender);
}

void MprisWatcher::registerPlayer(const QString &busName, const QString &owner) {
    auto bus = QDBusConnection::sessionBus();
    const QString resolvedOwner = owner.isEmpty() ? bus.interface()->serviceOwner(busName).value() : owner;
    if (!resolvedOwner.isEmpty()) m_ownerToBusName.insert(resolvedOwner, busName);
    if (m_sessions.contains(busName)) return;
    MprisSession s;
    s.busName = busName;
    s.playbackStatus = QStringLiteral("Stopped");
    s.lastUpdatedMs = QDateTime::currentMSecsSinceEpoch();
    m_sessions.insert(busName, s);

    bus.connect(busName, kMprisPath, kPropsIface, QStringLiteral("PropertiesChanged"),
                this, SLOT(onPropertiesChanged(QString,QVariantMap,QStringList)));
    bus.connect(busName, kMprisPath, kMprisPlayerIface, QStringLiteral("Seeked"),
                this, SLOT(onSeeked(qlonglong)));

    fetchInitialState(busName);
}

void MprisWatcher::unregisterPlayer(const QString &busName) {
    if (!m_sessions.remove(busName)) return;
    for (auto it = m_ownerToBusName.begin(); it != m_ownerToBusName.end(); ) {
        if (it.value() == busName) it = m_ownerToBusName.erase(it);
        else ++it;
    }
    auto bus = QDBusConnection::sessionBus();
    bus.disconnect(busName, kMprisPath, kPropsIface, QStringLiteral("PropertiesChanged"),
                   this, SLOT(onPropertiesChanged(QString,QVariantMap,QStringList)));
    bus.disconnect(busName, kMprisPath, kMprisPlayerIface, QStringLiteral("Seeked"),
                   this, SLOT(onSeeked(qlonglong)));
    emit sessionsChanged();
}

void MprisWatcher::fetchInitialState(const QString &busName) {
    auto bus = QDBusConnection::sessionBus();
    auto fetchIface = [&](const QString &iface, bool isRoot) {
        QDBusMessage call = QDBusMessage::createMethodCall(busName, kMprisPath, kPropsIface, QStringLiteral("GetAll"));
        call << iface;
        auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(call), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, busName, isRoot](QDBusPendingCallWatcher *w) {
            w->deleteLater();
            if (!m_sessions.contains(busName)) return;
            QDBusPendingReply<QVariantMap> reply = *w;
            if (!reply.isValid()) return;
            MprisSession &s = m_sessions[busName];
            const QVariantMap props = reply.value();
            if (isRoot) {
                s.identity = props.value(QStringLiteral("Identity")).toString();
                s.desktopEntry = props.value(QStringLiteral("DesktopEntry")).toString();
            } else {
                applyPlayerProperties(s, props);
            }
            s.lastUpdatedMs = QDateTime::currentMSecsSinceEpoch();
            emit sessionsChanged();
        });
    };
    fetchIface(kMprisRootIface, true);
    fetchIface(kMprisPlayerIface, false);
}

void MprisWatcher::onPropertiesChanged(const QString &interfaceName, const QVariantMap &changed, const QStringList &) {
    const QString busName = resolveBusName(message().service());
    if (busName.isEmpty() || !m_sessions.contains(busName)) return;
    MprisSession &s = m_sessions[busName];
    if (interfaceName == kMprisRootIface) {
        if (changed.contains(QStringLiteral("Identity"))) s.identity = changed.value(QStringLiteral("Identity")).toString();
        if (changed.contains(QStringLiteral("DesktopEntry"))) s.desktopEntry = changed.value(QStringLiteral("DesktopEntry")).toString();
    } else if (interfaceName == kMprisPlayerIface) {
        applyPlayerProperties(s, changed);
    }
    s.lastUpdatedMs = QDateTime::currentMSecsSinceEpoch();
    emit sessionsChanged();
}

void MprisWatcher::onSeeked(qlonglong positionUs) {
    const QString busName = resolveBusName(message().service());
    if (busName.isEmpty() || !m_sessions.contains(busName)) return;
    const qint64 posMs = qMax<qint64>(0, positionUs / 1000);
    m_sessions[busName].positionMs = posMs;
    m_sessions[busName].lastUpdatedMs = QDateTime::currentMSecsSinceEpoch();
    emit seeked(busName, posMs);
}

void MprisWatcher::applyPlayerProperties(MprisSession &s, const QVariantMap &props) {
    if (props.contains(QStringLiteral("PlaybackStatus")))
        s.playbackStatus = props.value(QStringLiteral("PlaybackStatus")).toString();
    if (props.contains(QStringLiteral("Rate")))
        s.rate = props.value(QStringLiteral("Rate")).toDouble();
    if (props.contains(QStringLiteral("Position")))
        s.positionMs = qMax<qint64>(0, props.value(QStringLiteral("Position")).toLongLong() / 1000);
    if (props.contains(QStringLiteral("CanPlay"))) s.canPlay = props.value(QStringLiteral("CanPlay")).toBool();
    if (props.contains(QStringLiteral("CanPause"))) s.canPause = props.value(QStringLiteral("CanPause")).toBool();
    if (props.contains(QStringLiteral("CanGoNext"))) s.canGoNext = props.value(QStringLiteral("CanGoNext")).toBool();
    if (props.contains(QStringLiteral("CanGoPrevious"))) s.canGoPrevious = props.value(QStringLiteral("CanGoPrevious")).toBool();
    if (props.contains(QStringLiteral("CanSeek"))) s.canSeek = props.value(QStringLiteral("CanSeek")).toBool();
    if (props.contains(QStringLiteral("Metadata"))) applyMetadata(s, unwrapMap(props.value(QStringLiteral("Metadata"))));
}

void MprisWatcher::applyMetadata(MprisSession &s, const QVariantMap &m) {
    if (m.contains(QStringLiteral("mpris:trackid"))) {
        const QVariant tv = m.value(QStringLiteral("mpris:trackid"));
        s.trackId = tv.canConvert<QDBusObjectPath>() ? tv.value<QDBusObjectPath>().path() : tv.toString();
    }
    TrackMetadata meta;
    meta.title = m.value(QStringLiteral("xesam:title")).toString();
    const QVariant artVar = m.value(QStringLiteral("xesam:artist"));
    if (artVar.canConvert<QStringList>()) meta.artist = artVar.toStringList().join(QStringLiteral(", "));
    else meta.artist = artVar.toString();
    meta.album = m.value(QStringLiteral("xesam:album")).toString();
    meta.albumArtist = m.value(QStringLiteral("xesam:albumArtist")).toStringList().join(QStringLiteral(", "));
    meta.genre = m.value(QStringLiteral("xesam:genre")).toStringList().join(QStringLiteral(", "));
    meta.url = m.value(QStringLiteral("xesam:url")).toString();
    meta.artUrl = m.value(QStringLiteral("mpris:artUrl")).toString();
    meta.trackNumber = m.value(QStringLiteral("xesam:trackNumber")).toInt();
    const qint64 lenUs = m.value(QStringLiteral("mpris:length")).toLongLong();
    if (lenUs > 0) {
        meta.durationMs = lenUs / 1000;
        meta.durationSec = int((meta.durationMs + 500) / 1000);
    }
    if (meta.url.startsWith(QStringLiteral("file://"))) {
        const QFileInfo fi(QUrl(meta.url).toLocalFile());
        if (fi.exists()) meta.fileModified = fi.lastModified().toSecsSinceEpoch();
    }
    // Optional non-standard ISRC tags sometimes exposed by players.
    for (const char *k : {"xesam:isrc", "mpris:isrc", "isrc"}) {
        const QString val = m.value(QLatin1String(k)).toString().trimmed();
        if (val.size() == 12) { meta.isrc = val; break; }
    }
    s.metadata = std::move(meta);
}

void MprisWatcher::refreshPosition(const QString &busName) {
    if (!m_sessions.contains(busName)) return;
    QDBusMessage call = QDBusMessage::createMethodCall(busName, kMprisPath, kPropsIface, QStringLiteral("Get"));
    call << kMprisPlayerIface << QStringLiteral("Position");
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(call), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, busName](QDBusPendingCallWatcher *watcher) {
        watcher->deleteLater();
        if (!m_sessions.contains(busName)) return;
        QDBusPendingReply<QVariant> reply = *watcher;
        if (!reply.isValid()) return;
        const qint64 posMs = qMax<qint64>(0, reply.value().toLongLong() / 1000);
        m_sessions[busName].positionMs = posMs;
        emit seeked(busName, posMs);
    });
}

void MprisWatcher::callPlayerMethod(const QString &busName, const QString &method, const QVariantList &args) {
    if (busName.isEmpty()) return;
    QDBusMessage call = QDBusMessage::createMethodCall(busName, kMprisPath, kMprisPlayerIface, method);
    call.setArguments(args);
    QDBusConnection::sessionBus().asyncCall(call);
}

void MprisWatcher::playPause(const QString &busName) { callPlayerMethod(busName, QStringLiteral("PlayPause")); }
void MprisWatcher::next(const QString &busName) { callPlayerMethod(busName, QStringLiteral("Next")); }
void MprisWatcher::previous(const QString &busName) { callPlayerMethod(busName, QStringLiteral("Previous")); }

void MprisWatcher::seekTo(const QString &busName, qint64 positionMs) {
    if (!m_sessions.contains(busName)) return;
    const auto &s = m_sessions[busName];
    if (!s.canSeek || s.trackId.isEmpty()) return;
    callPlayerMethod(busName, QStringLiteral("SetPosition"),
                     {QVariant::fromValue(QDBusObjectPath(s.trackId)), QVariant::fromValue(qlonglong(qMax<qint64>(0, positionMs) * 1000))});
}

} // namespace lyricglass
