// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include "LyricsTypes.h"

#include <QObject>
#include <QProcess>

namespace lyricglass {

// Manages the isolated lyricglass-helper subprocess over length-framed JSON stdio.
class HelperClient : public QObject {
    Q_OBJECT
public:
    explicit HelperClient(const QString &helperPath = {}, QObject *parent = nullptr);
    ~HelperClient() override;

    bool ensureStarted();
    void lookup(const LookupRequest &req);
    void cancel(quint64 ticket);
    void shutdown();

signals:
    void partialResult(quint64 ticket, const lyricglass::LyricsDocument &doc);
    void finished(const lyricglass::LookupResult &result);

private:
    void onReadyRead();
    void handleFrame(const QByteArray &payload);
    void sendJson(const QJsonObject &obj);
    QString resolveHelperPath() const;

    QString m_configuredPath;
    QProcess m_proc;
    QByteArray m_rxBuf;
    int m_restartAttempts = 0;
};

} // namespace lyricglass
