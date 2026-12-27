// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "SecretStore.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QStandardPaths>
#include <memory>

#ifdef HAVE_KF6_WALLET
#include <KWallet>
#endif

namespace lyricglass {

namespace {
const QString kFolder = QStringLiteral("LyricGlass");
}

SecretStore::SecretStore() {
#ifdef HAVE_KF6_WALLET
    m_usingKWallet = KWallet::Wallet::isEnabled();
#endif
}

QString SecretStore::fallbackPath(const QString &key) const {
    const QString safe = QString(key).replace('/', '_').replace("..", "");
    return QStandardPaths::writableLocation(QStandardPaths::ConfigLocation)
           + QStringLiteral("/lyricglass/secrets/") + safe + QStringLiteral(".secret");
}

QString SecretStore::read(const QString &key) const {
#ifdef HAVE_KF6_WALLET
    if (m_usingKWallet) {
        std::unique_ptr<KWallet::Wallet> w(KWallet::Wallet::openWallet(KWallet::Wallet::LocalWallet(), 0));
        if (w && w->isOpen() && w->hasFolder(kFolder) && w->setFolder(kFolder)) {
            QString val;
            if (w->readPassword(key, val) == 0 && !val.isEmpty()) return val;
        }
    }
#endif
    QFile f(fallbackPath(key));
    if (!f.open(QIODevice::ReadOnly)) return {};
    return QString::fromUtf8(f.read(2048)).trimmed();
}

bool SecretStore::write(const QString &key, const QString &value) const {
    if (value.trimmed().isEmpty()) return clear(key);
#ifdef HAVE_KF6_WALLET
    if (m_usingKWallet) {
        std::unique_ptr<KWallet::Wallet> w(KWallet::Wallet::openWallet(KWallet::Wallet::LocalWallet(), 0));
        if (w && w->isOpen()) {
            if (!w->hasFolder(kFolder)) w->createFolder(kFolder);
            if (w->setFolder(kFolder) && w->writePassword(key, value.trimmed()) == 0) return true;
        }
    }
#endif
    const QString path = fallbackPath(key);
    QDir().mkpath(QFileInfo(path).path());
    QSaveFile f(path);
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    f.write(value.trimmed().toUtf8());
    return f.commit();
}

bool SecretStore::clear(const QString &key) const {
#ifdef HAVE_KF6_WALLET
    if (m_usingKWallet) {
        std::unique_ptr<KWallet::Wallet> w(KWallet::Wallet::openWallet(KWallet::Wallet::LocalWallet(), 0));
        if (w && w->isOpen() && w->hasFolder(kFolder) && w->setFolder(kFolder)) {
            w->removeEntry(key);
        }
    }
#endif
    return !QFile::exists(fallbackPath(key)) || QFile::remove(fallbackPath(key));
}

void SecretStore::clearAll() const {
    clear(QStringLiteral("lrcred.contact"));
    clear(QStringLiteral("betterlyrics.key"));
    QDir(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/lyricglass/secrets")).removeRecursively();
}

} // namespace lyricglass
