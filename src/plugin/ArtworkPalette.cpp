// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "ArtworkPalette.h"

#include <QImage>
#include <QUrl>

namespace lyricglass {

QColor ArtworkPalette::extractAccent(const QString &artUrl, const QColor &fallback) {
    // Strictly refuse remote downloads.
    if (!artUrl.startsWith(QStringLiteral("file://"))) return fallback;
    const QString path = QUrl(artUrl).toLocalFile();
    QImage img(path);
    if (img.isNull()) return fallback;

    const QImage small = img.scaled(24, 24, Qt::IgnoreAspectRatio, Qt::FastTransformation)
                             .convertToFormat(QImage::Format_RGB32);
    double sumR = 0, sumG = 0, sumB = 0, totalW = 0;
    for (int y = 0; y < small.height(); ++y) {
        const QRgb *row = reinterpret_cast<const QRgb *>(small.constScanLine(y));
        for (int x = 0; x < small.width(); ++x) {
            const QColor c(row[x]);
            const double s = c.saturationF();
            const double v = c.valueF();
            // Favor vibrant mid-tones; avoid pure black/white backgrounds.
            if (v < 0.14 || v > 0.96) continue;
            const double w = 0.15 + s * s * 2.4;
            sumR += c.redF() * w;
            sumG += c.greenF() * w;
            sumB += c.blueF() * w;
            totalW += w;
        }
    }
    if (totalW <= 0.01) return fallback;
    QColor accent = QColor::fromRgbF(sumR / totalW, sumG / totalW, sumB / totalW);
    float h = 0, s = 0, l = 0;
    accent.getHslF(&h, &s, &l);
    // Keep accent readable and restrained on desktop glass.
    s = qBound(0.28f, s, 0.78f);
    l = qBound(0.56f, l, 0.78f);
    return QColor::fromHslF(qMax(0.0f, h), s, l);
}

} // namespace lyricglass
