// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "LyricGlassController.h"

#include <QQmlExtensionPlugin>
#include <qqml.h>

class LyricGlassPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {
        qmlRegisterType<lyricglass::LyricGlassController>(uri, 1, 0, "LyricGlassController");
    }
};

#include "LyricGlassPlugin.moc"
