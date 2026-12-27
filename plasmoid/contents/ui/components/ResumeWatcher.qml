// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from jaxparrow07/liquidglass-kde-widgets (GPL-3.0).
import org.kde.plasma.workspace.dbus as DBus

// Emits resumed() when the system wakes from suspend (logind PrepareForSleep).
// Loaded via a Loader in GlassSurface.qml: SignalWatcher requires Plasma 6.4+,
// so on Plasma 6.0-6.3 only this file gracefully fails to load, never the widget.
DBus.SignalWatcher {
    signal resumed()

    busType: DBus.BusType.System
    service: "org.freedesktop.login1"
    path: "/org/freedesktop/login1"
    iface: "org.freedesktop.login1.Manager"

    function dbusPrepareForSleep(sleeping) {
        if (!sleeping) resumed()
    }
}
