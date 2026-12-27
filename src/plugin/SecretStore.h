// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include <QString>

namespace lyricglass {

// Credential store using KF6::Wallet when built on KDE Plasma 6 systems,
// with owner-only (0600) XDG config fallback if KWallet is unavailable/disabled.
class SecretStore {
public:
    explicit SecretStore();

    QString read(const QString &key) const;
    bool write(const QString &key, const QString &value) const;
    bool clear(const QString &key) const;
    void clearAll() const;

    bool usingKWallet() const { return m_usingKWallet; }

private:
    QString fallbackPath(const QString &key) const;
    bool m_usingKWallet = false;
};

} // namespace lyricglass
