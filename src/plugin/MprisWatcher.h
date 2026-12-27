// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include "LyricsTypes.h"

#include <QDBusContext>
#include <QDBusObjectPath>
#include <QHash>
#include <QObject>
#include <QVariantMap>

namespace lyricglass {

struct MprisSession {
    QString busName;
    QString identity;
    QString desktopEntry;
    QString playbackStatus;   // "Playing", "Paused", "Stopped"
    QString trackId;          // mpris:trackid for SetPosition
    TrackMetadata metadata;
    qint64 positionMs = 0;
    double rate = 1.0;
    bool canPlay = false;
    bool canPause = false;
    bool canGoNext = false;
    bool canGoPrevious = false;
    bool canSeek = false;
    qint64 lastUpdatedMs = 0;
};

// Event-driven MPRIS2 watcher using session D-Bus signals (zero polling).
class MprisWatcher : public QObject, protected QDBusContext {
    Q_OBJECT
public:
    explicit MprisWatcher(QObject *parent = nullptr);

    void start();
    QList<MprisSession> sessions() const { return m_sessions.values(); }
    MprisSession session(const QString &busName) const { return m_sessions.value(busName); }

    void playPause(const QString &busName);
    void next(const QString &busName);
    void previous(const QString &busName);
    void seekTo(const QString &busName, qint64 positionMs);
    void refreshPosition(const QString &busName);

signals:
    void sessionsChanged();
    void seeked(const QString &busName, qint64 positionMs);

private slots:
    void onNameOwnerChanged(const QString &name, const QString &oldOwner, const QString &newOwner);
    void onPropertiesChanged(const QString &interfaceName, const QVariantMap &changed, const QStringList &invalidated);
    void onSeeked(qlonglong positionUs);

private:
    QString resolveBusName(const QString &sender) const;
    void registerPlayer(const QString &busName, const QString &owner = {});
    void unregisterPlayer(const QString &busName);
    void fetchInitialState(const QString &busName);
    void applyMetadata(MprisSession &s, const QVariantMap &meta);
    void applyPlayerProperties(MprisSession &s, const QVariantMap &props);
    void callPlayerMethod(const QString &busName, const QString &method, const QVariantList &args = {});

    QHash<QString, MprisSession> m_sessions;
    QHash<QString, QString> m_ownerToBusName;
};

} // namespace lyricglass
