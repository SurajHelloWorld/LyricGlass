// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include <QList>
#include <QString>
#include <QtGlobal>

namespace lyricglass {

struct PlayerCandidate {
    QString busName;
    QString identity;
    bool playing = false;
    bool acceptedAsMusic = false;
    int confidence = 0;
    int userPriority = 0;
    qint64 lastActiveMs = 0;
};

// Selects the best active music session with hysteresis to prevent ads,
// notifications, or short browser clips from hijacking a playing song.
class SessionSelector {
public:
    explicit SessionSelector(qint64 hysteresisMs = 1500);

    void setLockedBusName(const QString &busName);
    QString lockedBusName() const { return m_lockedBus; }

    void setHysteresisMs(qint64 ms) { m_hysteresisMs = qMax<qint64>(0, ms); }

    // Given the current list of candidates and a monotonic timestamp (ms),
    // returns the selected bus name (or empty string if none qualify).
    QString select(const QList<PlayerCandidate> &candidates, qint64 nowMs);

    void reset();
    QString activeBusName() const { return m_activeBus; }

private:
    int rank(const PlayerCandidate &c) const;

    QString m_lockedBus;
    QString m_activeBus;
    QString m_pendingChallenger;
    qint64 m_challengerSinceMs = -1;
    qint64 m_hysteresisMs = 1500;
};

} // namespace lyricglass
