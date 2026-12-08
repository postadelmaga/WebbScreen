/*
 * WebbScreen — optional async wrapper around the Plasma "executable" data engine.
 * SPDX-FileCopyrightText: 2026 postadelmaga
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Plasma 6 has no native QML API for writing binary files to disk, so local
 * disk caching, cache housekeeping and "Save a Copy to Pictures" are delegated
 * to curl / coreutils when `org.kde.plasma.plasma5support` is installed.
 *
 * The module is loaded dynamically at runtime rather than via a static QML
 * import: keeping the plugin 100% pure QML (zero compilation, full
 * cross-distro and KDE Store compatibility) while ensuring it still loads and
 * falls back cleanly to pure-QML XHR/streaming mode on minimal Plasma 6
 * installs or future Plasma versions that no longer ship plasma5support.
 */

import QtQuick

Item {
    id: shell

    /// True once the optional executable data engine has been loaded and
    /// reports valid; false when plasma5support is absent, in which case
    /// callers fall back to pure-QML HEAD probing and direct HTTPS streaming.
    property bool available: false

    property QtObject _engine: null
    property bool _loadFailed: false
    property int _jobCounter: 0
    property var _callbacks: ({})

    function _ensureEngine() {
        if (shell._engine || shell._loadFailed) {
            return shell._engine;
        }
        try {
            const obj = Qt.createQmlObject(
                'import org.kde.plasma.plasma5support as P5Support;'
                + 'P5Support.DataSource { engine: "executable"; connectedSources: [] }',
                shell,
                "WebbScreenShellEngine"
            );
            obj.newData.connect(shell._onNewData);
            shell._engine = obj;
        } catch (e) {
            shell._loadFailed = true;
            shell._engine = null;
        }
        return shell._engine;
    }

    function _onNewData(sourceName, data) {
        const callback = shell._callbacks[sourceName];
        delete shell._callbacks[sourceName];
        if (shell._engine) {
            shell._engine.disconnectSource(sourceName);
        }
        if (callback) {
            callback({
                code: data["exit code"] !== undefined ? data["exit code"] : 1,
                stdout: String(data["stdout"] || ""),
                stderr: String(data["stderr"] || "")
            });
        }
    }

    function isAvailable() {
        if (shell.available) {
            return true;
        }
        const eng = shell._ensureEngine();
        if (eng && eng.valid) {
            shell.available = true;
        }
        return shell.available;
    }

    /**
     * Runs `command` through /bin/sh and invokes
     * callback({ code, stdout, stderr }) when it finishes.
     */
    function run(command, callback) {
        if (!shell.isAvailable()) {
            if (callback) {
                callback({ code: 127, stdout: "", stderr: "executable data engine unavailable" });
            }
            return;
        }
        const source = "WEBBSCREEN_JOB=" + (++shell._jobCounter) + "; " + command;
        shell._callbacks[source] = callback;
        shell._engine.connectSource(source);
    }

    /// Single-quotes a string for safe interpolation into a shell command.
    function quote(value) {
        return "'" + String(value).replace(/\0/g, "").replace(/'/g, "'\\''") + "'";
    }

    Timer {
        id: probeTimer
        property int retries: 0
        interval: 250
        running: !shell.available && !shell._loadFailed
        repeat: true
        onTriggered: {
            if (shell.isAvailable() || shell._loadFailed || ++retries >= 12) {
                stop();
            }
        }
    }

    Component.onCompleted: shell.isAvailable()

    Component.onDestruction: {
        if (shell._engine) {
            for (const sourceName in shell._callbacks) {
                shell._engine.disconnectSource(sourceName);
            }
            shell._engine.newData.disconnect(shell._onNewData);
        }
        shell._callbacks = ({});
    }
}
