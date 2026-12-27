// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "LyricGlassController.h"
#include "LyricsCache.h"
#include "SecretStore.h"

#include <QQmlExtensionPlugin>
#include <qqml.h>

class LyricGlassSettings : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool usingKWallet READ usingKWallet CONSTANT)
public:
    explicit LyricGlassSettings(QObject *parent = nullptr) : QObject(parent) {}
    bool usingKWallet() const { return m_secrets.usingKWallet(); }
    Q_INVOKABLE bool hasSecret(const QString &key) const { return !m_secrets.read(key).isEmpty(); }
    Q_INVOKABLE bool saveSecret(const QString &key, const QString &value) { return m_secrets.write(key, value); }
    Q_INVOKABLE void clearSecret(const QString &key) { m_secrets.clear(key); }
    Q_INVOKABLE void clearAllSecrets() { m_secrets.clearAll(); }
    Q_INVOKABLE void clearLyricsCache() { m_cache.clearAll(); }
private:
    lyricglass::SecretStore m_secrets;
    lyricglass::LyricsCache m_cache;
};

class LyricGlassPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {
        qmlRegisterType<lyricglass::LyricGlassController>(uri, 1, 0, "LyricGlassController");
        qmlRegisterType<LyricGlassSettings>(uri, 1, 0, "LyricGlassSettings");
    }
};

#include "LyricGlassPlugin.moc"
