// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Pure-QML KDE Plasma 6 edition of LyricGlass (KDE Store 1-click install).
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.private.mpris as Mpris

import "components"
import "js/Classifier.js" as Classifier
import "js/Matcher.js" as Matcher
import "js/Parsers.js" as Parsers
import "js/Providers.js" as Providers
import "js/Cache.js" as Cache

PlasmoidItem {
    id: root

    // Completely transparent desktop container — no Plasma frame, border, or empty box.
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    readonly property bool isPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
                                 || Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property bool inEditMode: Boolean(Plasmoid.containment && Plasmoid.containment.editMode)

    // ToolTip properties belong directly on PlasmoidItem in Plasma 6.
    toolTipMainText: root.widgetVisible ? root.trackTitle : i18n("LyricGlass")
    toolTipSubText: root.widgetVisible
        ? (root.trackArtist + (root.providerName.length > 0 ? " · " + root.providerName : ""))
        : i18n("Waiting for music")

    // Active player & playback state
    property var activePlayer: null
    property string activePlayerKey: ""
    property string lockedPlayerKey: ""
    property string pendingPlayerKey: ""
    property double pendingSinceMs: 0

    property string trackKey: ""
    property string trackTitle: ""
    property string trackArtist: ""
    property string trackAlbum: ""
    property string localArtUrl: ""
    property double durationSec: 0
    property bool playing: false
    property bool paused: false
    property bool canGoNext: false
    property bool canGoPrevious: false
    property bool canPlayPause: false
    property bool canSeek: false

    // Synchronized lyrics state
    property int fetchTicket: 0
    property var lines: []
    property bool hasLyrics: false
    property bool isWordSynced: false
    property int activeLineIndex: -1
    property string providerName: ""
    property int trackOffsetMs: 0
    property bool lookupComplete: false
    property bool lookupInFlight: false
    property bool showLoader: false

    // Visibility & classification state
    property bool classificationAccepted: false
    property string manualOverrideKey: ""
    property string tempHiddenKey: ""
    property bool dimmed: false
    property bool pauseExpired: false

    // Monotonic playback clock interpolation
    property double anchorPosMs: 0
    property double anchorWallMs: 0
    property double anchorRate: 1.0
    property double positionMs: 0
    property double lastTickWallMs: 0

    readonly property color resolvedAccentColor: {
        var mode = Plasmoid.configuration.colorSchemeMode;
        if (mode === 1) return "#ffffff";
        if (mode === 2) return "#cbd5e1";
        if (mode === 3) {
            var c = String(Plasmoid.configuration.customAccentColor || "").trim();
            return c.length > 0 ? c : "#5cd6d0";
        }
        return Kirigami.Theme.highlightColor;
    }

    readonly property bool hasFallbackDisplay: {
        var nb = Plasmoid.configuration.hideBehaviorNoLyrics;
        return root.lookupComplete && !root.hasLyrics && nb > 0;
    }

    readonly property bool widgetVisible: {
        if (!Plasmoid.configuration.enabled) return false;
        if (!root.activePlayer || !root.trackTitle) return false;
        if (!root.classificationAccepted) return false;
        if (root.tempHiddenKey === root.trackKey && root.trackKey.length > 0) return false;
        if (!root.playing && !(root.paused && !root.pauseExpired)) return false;
        if (root.hasLyrics || root.lookupInFlight || root.hasFallbackDisplay) return true;
        return false;
    }

    // Native Plasma context menu actions
    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18n("Refresh Lyrics")
            icon.name: "view-refresh"
            enabled: root.trackTitle.length > 0
            onTriggered: root.refreshLyrics()
        },
        PlasmaCore.Action {
            text: i18n("Show Current Track Anyway")
            icon.name: "view-visible"
            enabled: root.trackKey.length > 0 && !root.classificationAccepted
            onTriggered: {
                root.manualOverrideKey = root.trackKey;
                root.tempHiddenKey = "";
                root.evaluateTrack(true);
            }
        },
        PlasmaCore.Action {
            text: i18n("Hide Temporarily")
            icon.name: "view-hidden"
            enabled: root.trackKey.length > 0
            onTriggered: root.tempHiddenKey = root.trackKey
        },
        PlasmaCore.Action {
            text: root.lockedPlayerKey.length > 0 ? i18n("Unlock Player") : i18n("Lock to Current Player")
            icon.name: root.lockedPlayerKey.length > 0 ? "object-unlocked" : "object-locked"
            enabled: root.lockedPlayerKey.length > 0 || root.activePlayerKey.length > 0
            onTriggered: {
                root.lockedPlayerKey = root.lockedPlayerKey.length > 0 ? "" : root.activePlayerKey;
                root.selectBestPlayer();
            }
        },
        PlasmaCore.Action {
            text: i18n("Reset Track Sync Offset")
            icon.name: "edit-undo"
            enabled: root.trackOffsetMs !== 0
            onTriggered: root.setTrackOffset(0)
        }
    ]

    Mpris.Mpris2Model {
        id: mprisModel
    }

    Connections {
        target: mprisModel
        ignoreUnknownSignals: true
        function onRowsInserted() { root.selectBestPlayer(); }
        function onRowsRemoved() { root.selectBestPlayer(); }
        function onDataChanged() { root.selectBestPlayer(); }
        function onModelReset() { root.selectBestPlayer(); }
    }

    // Track changes directly on the currently selected player container
    Connections {
        target: root.activePlayer
        ignoreUnknownSignals: true
        function onTrackChanged() { root.syncPlayerSnapshot(false); }
        function onArtistChanged() { root.syncPlayerSnapshot(false); }
        function onAlbumChanged() { root.syncPlayerSnapshot(false); }
        function onArtUrlChanged() { root.syncPlayerSnapshot(false); }
        function onLengthChanged() { root.syncPlayerSnapshot(false); }
        function onPlaybackStatusChanged() { root.syncPlayerSnapshot(true); }
        function onRateChanged() { root.resyncClockFromPlayer(); }
        function onPositionChanged() { root.resyncClockFromPlayer(); }
        function onCanGoNextChanged() { root.updateCapabilities(); }
        function onCanGoPreviousChanged() { root.updateCapabilities(); }
        function onCanPlayChanged() { root.updateCapabilities(); }
        function onCanPauseChanged() { root.updateCapabilities(); }
        function onCanSeekChanged() { root.updateCapabilities(); }
    }

    // React to live config changes
    Connections {
        target: Plasmoid.configuration
        function onEnabledChanged() { if (!Plasmoid.configuration.enabled) root.clearLyrics(); else root.selectBestPlayer(); }
        function onDetectionModeChanged() { root.selectBestPlayer(); }
        function onAllowlistChanged() { root.selectBestPlayer(); }
        function onBlocklistChanged() { root.selectBestPlayer(); }
        function onOfflineOnlyChanged() { if (!Plasmoid.configuration.offlineOnly && root.classificationAccepted && !root.hasLyrics) root.startLookup(); }
        function onEnabledProvidersChanged() { if (root.classificationAccepted) root.refreshLyrics(); }
        function onGlobalOffsetMsChanged() { root.updateActiveLine(); }
    }

    function playerKeyFor(p) {
        if (!p) return "";
        var de = String(p.desktopEntry || "").trim().toLowerCase();
        var id = String(p.identity || "").trim().toLowerCase();
        return id + "|" + de;
    }

    readonly property string autoFontFamily: {
        var preferred = ["SF Pro Display", "Inter Display", "Inter", "Plus Jakarta Sans", "Manrope", "DM Sans", "Geist", "Cantarell", "Noto Sans"];
        var installed = {};
        try {
            var list = Qt.fontFamilies();
            for (var i = 0; i < list.length; ++i) installed[String(list[i]).toLowerCase()] = String(list[i]);
            for (var j = 0; j < preferred.length; ++j) {
                var hit = installed[preferred[j].toLowerCase()];
                if (hit) return hit;
            }
        } catch (e) {}
        return "";
    }

    readonly property string resolvedFontFamily: {
        var custom = String(Plasmoid.configuration.fontFamily || "").trim();
        return custom.length > 0 ? custom : root.autoFontFamily;
    }

    function playerInfoFor(p) {
        var t = String(p.track || "").trim();
        var a = String(p.artist || "").trim();
        if (!a && t.length > 0) {
            var split = Matcher.splitTitleArtist(t);
            if (split.artist) {
                a = split.artist;
                t = split.title;
            }
        }
        return {
            identity: String(p.identity || ""),
            desktopEntry: String(p.desktopEntry || ""),
            title: t,
            artist: a,
            album: String(p.album || ""),
            durationSec: (Number(p.length || 0) > 0) ? Number(p.length) / 1000000.0 : 0
        };
    }

    function isLocalArtUrl(url) {
        // Strict privacy rule: never fetch remote album art over the network.
        var u = String(url || "").trim();
        return u.indexOf("file://") === 0 ? u : "";
    }

    function selectBestPlayer() {
        if (!Plasmoid.configuration.enabled) {
            root.activePlayer = null;
            root.activePlayerKey = "";
            return;
        }
        var CONTAINER_ROLE = Qt.UserRole + 1;
        var count = mprisModel.rowCount();
        var candidates = [];

        // Row 0 is the multiplex player; iterate individual players starting at 1.
        for (var i = 1; i < count; ++i) {
            var idx = mprisModel.index(i, 0);
            var p = mprisModel.data(idx, CONTAINER_ROLE);
            if (!p) continue;
            var key = root.playerKeyFor(p);
            if (!key) continue;
            var status = p.playbackStatus;
            var isPlaying = (status === Mpris.PlaybackStatus.Playing);
            var isPaused = (status === Mpris.PlaybackStatus.Paused);
            var info = root.playerInfoFor(p);
            var tKey = Cache.makeKey(info.title, info.artist, info.album, info.durationSec);
            var cls = Classifier.classify(
                info,
                Plasmoid.configuration.detectionMode,
                Plasmoid.configuration.allowlist,
                Plasmoid.configuration.blocklist,
                root.manualOverrideKey === tKey && tKey.length > 0
            );
            var rank = (isPlaying ? 1000 : (isPaused ? 250 : 0))
                     + (cls.accepted ? 500 : 0)
                     + cls.score
                     + (key === root.activePlayerKey ? 40 : 0);
            candidates.push({ player: p, key: key, playing: isPlaying, paused: isPaused, accepted: cls.accepted, rank: rank });
        }

        if (candidates.length === 0) {
            root.pendingPlayerKey = "";
            root.setActivePlayer(null, "");
            return;
        }

        var chosen = null;
        if (root.lockedPlayerKey.length > 0) {
            for (var li = 0; li < candidates.length; ++li) {
                if (candidates[li].key === root.lockedPlayerKey) {
                    chosen = candidates[li];
                    break;
                }
            }
            if (!chosen) {
                root.setActivePlayer(null, "");
                return;
            }
        } else {
            candidates.sort(function(a, b) { return b.rank - a.rank; });
            chosen = candidates[0];

            // 1500 ms hysteresis: don't let transient ads/videos steal focus from an active accepted song.
            var current = null;
            for (var ci = 0; ci < candidates.length; ++ci) {
                if (candidates[ci].key === root.activePlayerKey) { current = candidates[ci]; break; }
            }
            if (current && current.playing && current.accepted && chosen.key !== current.key && chosen.rank > current.rank) {
                var now = Date.now();
                if (root.pendingPlayerKey !== chosen.key) {
                    root.pendingPlayerKey = chosen.key;
                    root.pendingSinceMs = now;
                    hysteresisTimer.restart();
                    chosen = current;
                } else if (now - root.pendingSinceMs < 1500) {
                    chosen = current;
                } else {
                    root.pendingPlayerKey = "";
                }
            } else {
                root.pendingPlayerKey = "";
            }
        }

        root.setActivePlayer(chosen.player, chosen.key);
    }

    function setActivePlayer(p, key) {
        if (root.activePlayerKey === key && root.activePlayer === p) {
            root.syncPlayerSnapshot(false);
            return;
        }
        root.activePlayer = p;
        root.activePlayerKey = key;
        if (!p) {
            root.trackKey = "";
            root.trackTitle = "";
            root.trackArtist = "";
            root.trackAlbum = "";
            root.localArtUrl = "";
            root.durationSec = 0;
            root.playing = false;
            root.paused = false;
            root.classificationAccepted = false;
            root.clearLyrics();
            root.updateCapabilities();
            return;
        }
        root.updateCapabilities();
        try { if (typeof p.updatePosition === "function") p.updatePosition(); } catch (e) {}
        root.syncPlayerSnapshot(true);
    }

    function updateCapabilities() {
        var p = root.activePlayer;
        if (!p) {
            root.canGoNext = false;
            root.canGoPrevious = false;
            root.canPlayPause = false;
            root.canSeek = false;
            return;
        }
        root.canGoNext = Boolean(p.canGoNext);
        root.canGoPrevious = Boolean(p.canGoPrevious);
        root.canPlayPause = Boolean(p.canPlay || p.canPause);
        root.canSeek = Boolean(p.canSeek);
    }

    function syncPlayerSnapshot(forceClockResync) {
        var p = root.activePlayer;
        if (!p) return;

        var info = root.playerInfoFor(p);
        var newKey = info.title ? Cache.makeKey(info.title, info.artist, info.album, info.durationSec) : "";
        var status = p.playbackStatus;
        var nowPlaying = (status === Mpris.PlaybackStatus.Playing);
        var nowPaused = (status === Mpris.PlaybackStatus.Paused);
        var trackChanged = (newKey !== root.trackKey);

        root.trackTitle = info.title;
        root.trackArtist = info.artist;
        root.trackAlbum = info.album;
        root.localArtUrl = root.isLocalArtUrl(p.artUrl);
        root.durationSec = info.durationSec;

        if (nowPlaying !== root.playing || nowPaused !== root.paused) {
            root.playing = nowPlaying;
            root.paused = nowPaused;
            if (nowPlaying) {
                pauseHideTimer.stop();
                root.dimmed = false;
                root.pauseExpired = false;
            } else if (nowPaused) {
                root.dimmed = true;
                root.pauseExpired = false;
                pauseHideTimer.interval = Math.max(1000, Plasmoid.configuration.pauseHideSeconds * 1000);
                pauseHideTimer.restart();
            } else {
                pauseHideTimer.stop();
                root.dimmed = false;
                root.pauseExpired = true;
                root.clearLyrics();
            }
            forceClockResync = true;
        }

        if (trackChanged) {
            root.trackKey = newKey;
            root.tempHiddenKey = "";
            root.clearLyrics();
            root.resyncClockFromPlayer();
            root.evaluateTrack(false);
        } else if (forceClockResync) {
            root.resyncClockFromPlayer();
        }
    }

    function evaluateTrack(forceImmediate) {
        if (!root.activePlayer || !root.trackTitle) {
            root.classificationAccepted = false;
            return;
        }
        var info = root.playerInfoFor(root.activePlayer);
        var cls = Classifier.classify(
            info,
            Plasmoid.configuration.detectionMode,
            Plasmoid.configuration.allowlist,
            Plasmoid.configuration.blocklist,
            root.manualOverrideKey === root.trackKey && root.trackKey.length > 0
        );
        root.classificationAccepted = cls.accepted;
        if (!cls.accepted) {
            delayedMetaTimer.stop();
            root.clearLyrics();
            return;
        }

        // Check SQLite cache immediately so cached lyrics appear with zero delay.
        var cached = Cache.load(root.trackKey, Plasmoid.configuration.cacheExpireDays);
        root.trackOffsetMs = cached.offsetMs || 0;
        if (cached.hit) {
            if (cached.negative) {
                root.lookupComplete = true;
                root.lookupInFlight = false;
            } else if (cached.doc) {
                root.applyLyricsDoc(cached.doc);
                root.lookupComplete = true;
                root.lookupInFlight = false;
                return;
            }
            return;
        }

        // Give browsers/players up to 1200 ms to populate artist/duration before hitting the network.
        if (!forceImmediate && (!info.artist || info.durationSec <= 0)) {
            delayedMetaTimer.restart();
            return;
        }
        root.startLookup();
    }

    function clearLyrics() {
        Providers.cancelTicket(root.fetchTicket);
        root.fetchTicket += 1;
        delayedMetaTimer.stop();
        loadingDelayTimer.stop();
        root.lines = [];
        root.hasLyrics = false;
        root.isWordSynced = false;
        root.activeLineIndex = -1;
        root.providerName = "";
        root.lookupComplete = false;
        root.lookupInFlight = false;
        root.showLoader = false;
    }

    function applyLyricsDoc(doc) {
        if (!doc || !doc.lines || doc.lines.length === 0) return;
        root.lines = doc.lines;
        root.hasLyrics = true;
        root.isWordSynced = Number(doc.quality || 0) >= 3;
        root.providerName = String(doc.provider || "");
        root.showLoader = false;
        loadingDelayTimer.stop();
        root.updateActiveLine();
    }

    function startLookup() {
        if (!root.classificationAccepted || !root.trackTitle || !root.trackArtist) return;
        if (Plasmoid.configuration.offlineOnly) {
            root.lookupComplete = true;
            root.lookupInFlight = false;
            return;
        }
        Providers.cancelTicket(root.fetchTicket);
        root.fetchTicket += 1;
        var ticket = root.fetchTicket;
        var key = root.trackKey;

        root.lookupInFlight = true;
        root.lookupComplete = false;
        root.showLoader = false;
        loadingDelayTimer.restart();

        var meta = {
            title: root.trackTitle,
            artist: root.trackArtist,
            album: root.trackAlbum,
            durationSec: root.durationSec
        };

        Providers.lookup(
            ticket,
            meta,
            Plasmoid.configuration.enabledProviders,
            function onPartial(t, doc) {
                if (t !== root.fetchTicket || key !== root.trackKey) return;
                root.applyLyricsDoc(doc);
            },
            function onFinished(t, doc, hadTransient) {
                if (t !== root.fetchTicket || key !== root.trackKey) return;
                loadingDelayTimer.stop();
                root.lookupInFlight = false;
                root.lookupComplete = true;
                root.showLoader = false;
                if (doc && doc.lines && doc.lines.length > 0) {
                    root.applyLyricsDoc(doc);
                    Cache.save(key, doc);
                } else if (!hadTransient && !root.hasLyrics) {
                    Cache.saveNegative(key, 3600);
                }
            }
        );
    }

    function refreshLyrics() {
        if (!root.trackTitle) return;
        root.clearLyrics();
        root.evaluateTrack(true);
    }

    function setTrackOffset(ms) {
        var clamped = Math.max(-10000, Math.min(10000, Math.round(ms)));
        root.trackOffsetMs = clamped;
        if (root.trackKey) Cache.saveOffset(root.trackKey, clamped);
        root.updateActiveLine();
    }

    function resyncClockFromPlayer() {
        var p = root.activePlayer;
        if (!p) return;
        var posMs = Number(p.position || 0) / 1000.0;
        var rate = Number(p.rate || 1.0);
        if (!(rate > 0)) rate = 1.0;
        root.anchorPosMs = Math.max(0, posMs);
        root.anchorWallMs = Date.now();
        root.anchorRate = rate;
        root.positionMs = root.anchorPosMs;
        root.lastTickWallMs = root.anchorWallMs;
        root.updateActiveLine();
    }

    function updateActiveLine() {
        var list = root.lines;
        if (!list || list.length === 0) { root.activeLineIndex = -1; return; }
        var effectiveMs = root.positionMs + Plasmoid.configuration.globalOffsetMs + root.trackOffsetMs;
        var best = -1;
        for (var i = 0; i < list.length; ++i) {
            var st = list[i].startMs;
            if (st < 0) continue;
            if (st <= effectiveMs) best = i;
            else break;
        }
        if (best !== root.activeLineIndex) root.activeLineIndex = best;
    }

    function seekToMs(ms) {
        var p = root.activePlayer;
        if (!p || !root.canSeek || ms < 0) return;
        var targetMs = Math.max(0, ms - Plasmoid.configuration.globalOffsetMs - root.trackOffsetMs);
        try {
            if (typeof p.setPosition === "function") {
                p.setPosition(Math.round(targetMs * 1000));
                root.anchorPosMs = targetMs;
                root.anchorWallMs = Date.now();
                root.positionMs = targetMs;
                root.updateActiveLine();
            }
        } catch (e) {}
    }

    // Delayed metadata grace timer (1200 ms)
    Timer {
        id: delayedMetaTimer
        interval: 1200
        repeat: false
        onTriggered: if (root.classificationAccepted && !root.hasLyrics && !root.lookupInFlight) root.startLookup()
    }

    // 300 ms loading waveform delay so cached hits never flash
    Timer {
        id: loadingDelayTimer
        interval: 300
        repeat: false
        onTriggered: if (root.lookupInFlight && !root.hasLyrics) root.showLoader = true
    }

    // Pause auto-hide timer
    Timer {
        id: pauseHideTimer
        interval: 10000
        repeat: false
        onTriggered: root.pauseExpired = true
    }

    // Hysteresis follow-up timer
    Timer {
        id: hysteresisTimer
        interval: 1550
        repeat: false
        onTriggered: root.selectBestPlayer()
    }

    // VSync-locked monotonic playback clock (60/120/144/165 Hz) — STOPPED whenever hidden or paused.
    FrameAnimation {
        id: syncFrame
        running: root.playing && root.widgetVisible && root.hasLyrics
        onTriggered: {
            var now = Date.now();
            // Detect suspend/resume or large clock jump (> 2 s) and resync from MPRIS.
            if (root.lastTickWallMs > 0 && Math.abs(now - root.lastTickWallMs) > 2000) {
                if (root.activePlayer && typeof root.activePlayer.updatePosition === "function") {
                    try { root.activePlayer.updatePosition(); } catch (e) {}
                }
                root.resyncClockFromPlayer();
                return;
            }
            root.lastTickWallMs = now;
            root.positionMs = root.anchorPosMs + (now - root.anchorWallMs) * root.anchorRate;
            root.updateActiveLine();
        }
    }

    // Gentle drift correction while visible & playing (never polls while hidden/paused).
    Timer {
        id: driftTimer
        interval: 5000
        repeat: true
        running: root.playing && root.widgetVisible && root.activePlayer !== null
        onTriggered: {
            if (root.activePlayer && typeof root.activePlayer.updatePosition === "function") {
                try { root.activePlayer.updatePosition(); } catch (e) {}
            }
        }
    }

    Component.onCompleted: selectBestPlayer()

    // Panel single-line representation
    compactRepresentation: Item {
        Layout.maximumWidth: Plasmoid.configuration.panelMaxWidth
        Layout.preferredWidth: (root.widgetVisible || root.inEditMode) ? Math.min(Plasmoid.configuration.panelMaxWidth, panelLabel.implicitWidth + 26) : 0
        Layout.fillHeight: true

        RowLayout {
            anchors.fill: parent
            anchors.margins: 4
            spacing: 6
            visible: root.widgetVisible || root.inEditMode
            Rectangle {
                width: 6; height: 6; radius: 3
                color: root.resolvedAccentColor
                visible: root.playing
            }
            PlasmaComponents.Label {
                id: panelLabel
                Layout.fillWidth: true
                elide: Text.ElideRight
                font.family: root.resolvedFontFamily
                font.weight: Font.DemiBold
                text: {
                    if (root.activeLineIndex >= 0 && root.activeLineIndex < root.lines.length)
                        return root.lines[root.activeLineIndex].text;
                    return root.widgetVisible ? root.trackTitle : (root.inEditMode ? i18n("LyricGlass") : "");
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.expanded = !root.expanded
        }
    }

    // Desktop & Panel-popup full representation
    fullRepresentation: Item {
        id: fullRoot
        implicitWidth: Plasmoid.configuration.layoutMode === 2 ? 480 : 620
        implicitHeight: Plasmoid.configuration.layoutMode === 2 ? 96
                      : Plasmoid.configuration.layoutMode === 3 ? 400 : 260

        readonly property int layoutMode: Plasmoid.configuration.layoutMode
        readonly property bool useGlass: layoutMode === 1 || layoutMode === 3
        readonly property bool activeVisible: root.widgetVisible || root.inEditMode

        opacity: !activeVisible ? 0.0 : (root.dimmed ? 0.56 : 1.0)
        scale: activeVisible ? 1.0 : 0.96
        Behavior on opacity { enabled: !Plasmoid.configuration.reducedMotion; NumberAnimation { duration: 420; easing.type: Easing.OutQuint } }
        Behavior on scale { enabled: !Plasmoid.configuration.reducedMotion; NumberAnimation { duration: 460; easing.type: Easing.OutQuint } }

        HoverHandler { id: hoverHandler }

        GlassSurface {
            anchors.fill: parent
            visible: fullRoot.useGlass && fullRoot.activeVisible
            visibilitySource: fullRoot
            containmentRef: Plasmoid.containment
            wallpaperPath: Plasmoid.configuration.wallpaperPath
            accentColor: root.resolvedAccentColor
            cornerRadius: Plasmoid.configuration.cornerRadius
            roundness: Plasmoid.configuration.roundnessX10 / 10.0
            bevelWidth: Plasmoid.configuration.bevelWidth
            refractIOR: Plasmoid.configuration.refractIORx100 / 100.0
            refractScale: Plasmoid.configuration.refractionStrength
            chromaStrength: Math.min(1.0, Plasmoid.configuration.dispersionStrength > 1.0 ? Plasmoid.configuration.dispersionStrength / 10.0 : Plasmoid.configuration.dispersionStrength)
            blurRadius: Plasmoid.configuration.blurStrength
            blurAlgorithm: Plasmoid.configuration.blurAlgorithm
            specStrength: Plasmoid.configuration.specStrengthPct / 100.0
            realtimeRefraction: Plasmoid.configuration.realtimeRefraction
            tintOpacity: Plasmoid.configuration.glassTintOpacity
            reducedEffects: Plasmoid.configuration.reducedEffects
            trackDragPosition: root.inEditMode
        }

        // Subtle Edit Mode discoverability frame (invisible during normal use).
        Rectangle {
            anchors.fill: parent
            visible: root.inEditMode && !root.widgetVisible
            radius: Plasmoid.configuration.cornerRadius
            color: Qt.rgba(0.24, 0.68, 0.91, 0.08)
            border.width: 1
            border.color: Qt.rgba(0.24, 0.68, 0.91, 0.72)
            PlasmaComponents.Label {
                anchors.centerIn: parent
                text: i18n("LyricGlass · Hidden until music plays")
                opacity: 0.85
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: fullRoot.useGlass ? 22 : 8
            spacing: 8
            visible: fullRoot.activeVisible && root.widgetVisible

            // Optional local artwork & track metadata header
            RowLayout {
                Layout.fillWidth: true
                visible: (fullRoot.useGlass && Plasmoid.configuration.showArtwork) || root.hasFallbackDisplay
                spacing: 12

                Image {
                    width: fullRoot.layoutMode === 3 ? 46 : 36
                    height: width
                    source: root.localArtUrl
                    fillMode: Image.PreserveAspectCrop
                    visible: root.localArtUrl.length > 0 && Plasmoid.configuration.showArtwork
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.family: root.resolvedFontFamily
                        font.weight: Font.DemiBold
                        text: root.trackTitle
                    }
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        opacity: 0.72
                        font.family: root.resolvedFontFamily
                        font.pixelSize: 12
                        text: root.trackArtist
                            + (root.providerName.length > 0 ? " · " + root.providerName : "")
                            + (root.hasFallbackDisplay && Plasmoid.configuration.hideBehaviorNoLyrics === 3 ? " · ♪" : "")
                    }
                }
            }

            // Synchronized lyrics viewport (silky Flickable + Column + soft top/bottom edge fade mask)
            Item {
                id: lyricsViewport
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                Item {
                    id: edgeFadeMask
                    width: lyricsViewport.width
                    height: lyricsViewport.height
                    visible: false
                    layer.enabled: !Plasmoid.configuration.reducedEffects
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0.00; color: "transparent" }
                            GradientStop { position: 0.16; color: "#ffffff" }
                            GradientStop { position: 0.84; color: "#ffffff" }
                            GradientStop { position: 1.00; color: "transparent" }
                        }
                    }
                }

                Flickable {
                    id: lyricsFlick
                    anchors.fill: parent
                    visible: root.hasLyrics
                    contentWidth: width
                    contentHeight: lyricsColumn.height
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: true
                    clip: true

                    layer.enabled: root.hasLyrics && !Plasmoid.configuration.reducedEffects
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: edgeFadeMask
                    }

                    readonly property bool userScrolling: dragging || flicking
                    property real targetScrollY: {
                        var idx = root.activeLineIndex;
                        if (idx < 0 || idx >= lyricsRepeater.count) return 0;
                        var item = lyricsRepeater.itemAt(idx);
                        if (!item) return 0;
                        var desired = lyricsColumn.y + item.y + item.height * 0.5 - height * 0.46;
                        var maxScroll = Math.max(0, contentHeight - height);
                        return Math.max(0, Math.min(maxScroll, desired));
                    }

                    onTargetScrollYChanged: {
                        if (!userScrolling) {
                            if (Plasmoid.configuration.reducedMotion || scrollAnim.duration <= 0) {
                                scrollAnim.stop();
                                contentY = targetScrollY;
                            } else {
                                scrollAnim.to = targetScrollY;
                                scrollAnim.restart();
                            }
                        }
                    }

                    NumberAnimation {
                        id: scrollAnim
                        target: lyricsFlick
                        property: "contentY"
                        duration: Math.max(120, Plasmoid.configuration.scrollDurationMs)
                        easing.type: Easing.OutQuint
                    }

                    Column {
                        id: lyricsColumn
                        width: lyricsFlick.width
                        topPadding: Math.max(24, lyricsFlick.height * 0.36)
                        bottomPadding: Math.max(24, lyricsFlick.height * 0.36)
                        spacing: 12

                        Repeater {
                            id: lyricsRepeater
                            model: root.lines
                            delegate: LyricRow {
                                width: lyricsColumn.width
                                lineData: modelData
                                // Only push VSync positionMs updates to the active row!
                                positionMs: index === root.activeLineIndex
                                    ? (root.positionMs + Plasmoid.configuration.globalOffsetMs + root.trackOffsetMs)
                                    : -1
                                isActive: index === root.activeLineIndex
                                distanceFromActive: Math.abs(index - Math.max(0, root.activeLineIndex))
                                wordHighlightEnabled: Plasmoid.configuration.wordHighlightEnabled
                                showShadow: Plasmoid.configuration.showTextShadow
                                fontFamily: root.resolvedFontFamily
                                fontSize: Plasmoid.configuration.fontSize
                                fontWeight: Plasmoid.configuration.fontWeight
                                textAlign: Plasmoid.configuration.textAlignment === 0 ? Text.AlignLeft
                                         : Plasmoid.configuration.textAlignment === 2 ? Text.AlignRight
                                         : Text.AlignHCenter
                                reducedMotion: Plasmoid.configuration.reducedMotion
                                onClicked: function(ms) { root.seekToMs(ms); }
                            }
                        }
                    }
                }

                WaveLoader {
                    anchors.centerIn: parent
                    active: root.showLoader && Plasmoid.configuration.showLoadingAnimation
                    accentColor: root.resolvedAccentColor
                }
            }

            // Minimal hover-revealed transport & offset controls
            HoverControls {
                Layout.fillWidth: true
                playing: root.playing
                canGoPrevious: root.canGoPrevious
                canPlayPause: root.canPlayPause
                canGoNext: root.canGoNext
                trackOffsetMs: root.trackOffsetMs
                visible: Plasmoid.configuration.showControlsOnHover
                opacity: (hoverHandler.hovered || fullRoot.layoutMode === 3) ? 1.0 : 0.0
                Behavior on opacity { enabled: !Plasmoid.configuration.reducedMotion; NumberAnimation { duration: 220 } }
                onPreviousClicked: if (root.activePlayer && typeof root.activePlayer.Previous === "function") { try { root.activePlayer.Previous(); } catch (e) {} }
                onPlayPauseClicked: if (root.activePlayer && typeof root.activePlayer.PlayPause === "function") { try { root.activePlayer.PlayPause(); } catch (e) {} }
                onNextClicked: if (root.activePlayer && typeof root.activePlayer.Next === "function") { try { root.activePlayer.Next(); } catch (e) {} }
                onRefreshClicked: root.refreshLyrics()
                onAdjustOffset: function(delta) { root.setTrackOffset(root.trackOffsetMs + delta); }
                onResetOffset: root.setTrackOffset(0)
            }
        }
    }
}
