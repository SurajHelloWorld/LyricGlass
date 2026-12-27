// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "SyncClock.h"

namespace lyricglass {

SyncClock::SyncClock() {
    m_timer.start();
}

qint64 SyncClock::currentMonotonicMs(qint64 overrideMs) const {
    return overrideMs >= 0 ? overrideMs : m_timer.elapsed();
}

void SyncClock::anchor(qint64 positionMs, bool playing, double rate, qint64 nowMonotonicMs) {
    m_anchorPosMs = qMax<qint64>(0, positionMs);
    m_anchorMonoMs = currentMonotonicMs(nowMonotonicMs);
    m_playing = playing;
    m_rate = (rate > 0.05 && rate <= 8.0) ? rate : 1.0;
}

void SyncClock::setPlaying(bool playing, qint64 nowMonotonicMs) {
    if (m_playing == playing) return;
    const qint64 now = currentMonotonicMs(nowMonotonicMs);
    m_anchorPosMs = rawPositionMs(now);
    m_anchorMonoMs = now;
    m_playing = playing;
}

void SyncClock::setRate(double rate, qint64 nowMonotonicMs) {
    const qint64 now = currentMonotonicMs(nowMonotonicMs);
    m_anchorPosMs = rawPositionMs(now);
    m_anchorMonoMs = now;
    m_rate = (rate > 0.05 && rate <= 8.0) ? rate : 1.0;
}

void SyncClock::seek(qint64 positionMs, qint64 nowMonotonicMs) {
    m_anchorPosMs = qMax<qint64>(0, positionMs);
    m_anchorMonoMs = currentMonotonicMs(nowMonotonicMs);
}

void SyncClock::reset() {
    m_anchorPosMs = 0;
    m_anchorMonoMs = m_timer.elapsed();
    m_playing = false;
    m_rate = 1.0;
    m_trackOffsetMs = 0;
}

void SyncClock::setGlobalOffsetMs(qint64 offsetMs) {
    m_globalOffsetMs = qBound(-kMaxOffsetMs, offsetMs, kMaxOffsetMs);
}

void SyncClock::setTrackOffsetMs(qint64 offsetMs) {
    m_trackOffsetMs = qBound(-kMaxOffsetMs, offsetMs, kMaxOffsetMs);
}

qint64 SyncClock::rawPositionMs(qint64 nowMonotonicMs) const {
    if (!m_playing) return m_anchorPosMs;
    const qint64 now = currentMonotonicMs(nowMonotonicMs);
    const qint64 elapsed = qMax<qint64>(0, now - m_anchorMonoMs);
    return m_anchorPosMs + qint64(double(elapsed) * m_rate);
}

qint64 SyncClock::effectivePositionMs(qint64 nowMonotonicMs) const {
    return qMax<qint64>(0, rawPositionMs(nowMonotonicMs) + m_globalOffsetMs + m_trackOffsetMs);
}

} // namespace lyricglass
