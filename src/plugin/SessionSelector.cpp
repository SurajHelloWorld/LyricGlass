// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "SessionSelector.h"

namespace lyricglass {

SessionSelector::SessionSelector(qint64 hysteresisMs)
    : m_hysteresisMs(qMax<qint64>(0, hysteresisMs)) {}

void SessionSelector::setLockedBusName(const QString &busName) {
    m_lockedBus = busName;
    m_pendingChallenger.clear();
    m_challengerSinceMs = -1;
}

void SessionSelector::reset() {
    m_activeBus.clear();
    m_pendingChallenger.clear();
    m_challengerSinceMs = -1;
}

int SessionSelector::rank(const PlayerCandidate &c) const {
    if (!c.acceptedAsMusic && c.busName != m_lockedBus) return -1;
    int score = c.confidence + c.userPriority;
    if (c.playing) score += 1000;
    if (c.busName == m_activeBus) score += 150;
    return score;
}

QString SessionSelector::select(const QList<PlayerCandidate> &candidates, qint64 nowMs) {
    if (!m_lockedBus.isEmpty()) {
        for (const auto &c : candidates) {
            if (c.busName == m_lockedBus) {
                m_activeBus = c.busName;
                m_pendingChallenger.clear();
                return m_activeBus;
            }
        }
        // Locked player disappeared: fall back gracefully until it returns or user unlocks.
        m_activeBus.clear();
        return {};
    }

    const PlayerCandidate *best = nullptr;
    int bestRank = -1;
    const PlayerCandidate *current = nullptr;

    for (const auto &c : candidates) {
        if (c.busName == m_activeBus) current = &c;
        const int r = rank(c);
        if (r > bestRank) {
            bestRank = r;
            best = &c;
        }
    }

    if (!best) {
        reset();
        return {};
    }

    // If current active player is still valid & playing, require challenger hysteresis.
    const bool currentValid = current && current->acceptedAsMusic;
    if (currentValid && best->busName != current->busName && current->playing) {
        if (m_pendingChallenger != best->busName) {
            m_pendingChallenger = best->busName;
            m_challengerSinceMs = nowMs;
            return current->busName;
        }
        if (nowMs - m_challengerSinceMs < m_hysteresisMs) {
            return current->busName;
        }
    }

    // Preserve paused legitimate music session over a stopped player.
    if (currentValid && !current->playing && !best->playing && best->busName != current->busName) {
        return current->busName;
    }

    m_pendingChallenger.clear();
    m_challengerSinceMs = -1;
    m_activeBus = best->busName;
    return m_activeBus;
}

} // namespace lyricglass
