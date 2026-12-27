// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include <QElapsedTimer>
#include <QtGlobal>

namespace lyricglass {

// Drift-free monotonic playback clock anchored to MPRIS2 position updates.
// Supports playback rate, seek resync, suspend/resume jumps, and ±10s/50ms offsets.
class SyncClock {
public:
    static constexpr qint64 kMaxOffsetMs = 10000;

    SyncClock();

    void anchor(qint64 positionMs, bool playing, double rate = 1.0, qint64 nowMonotonicMs = -1);
    void setPlaying(bool playing, qint64 nowMonotonicMs = -1);
    void setRate(double rate, qint64 nowMonotonicMs = -1);
    void seek(qint64 positionMs, qint64 nowMonotonicMs = -1);
    void reset();

    void setGlobalOffsetMs(qint64 offsetMs);
    void setTrackOffsetMs(qint64 offsetMs);
    qint64 globalOffsetMs() const { return m_globalOffsetMs; }
    qint64 trackOffsetMs() const { return m_trackOffsetMs; }

    bool isPlaying() const { return m_playing; }
    double rate() const { return m_rate; }

    qint64 rawPositionMs(qint64 nowMonotonicMs = -1) const;
    qint64 effectivePositionMs(qint64 nowMonotonicMs = -1) const;

private:
    qint64 currentMonotonicMs(qint64 overrideMs) const;

    mutable QElapsedTimer m_timer;
    qint64 m_anchorPosMs = 0;
    qint64 m_anchorMonoMs = 0;
    qint64 m_globalOffsetMs = 0;
    qint64 m_trackOffsetMs = 0;
    double m_rate = 1.0;
    bool m_playing = false;
};

} // namespace lyricglass
