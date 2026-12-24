/*
 * WebbScreen — configuration page.
 * SPDX-FileCopyrightText: 2026 postadelmaga
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kquickcontrols as KQC
import org.kde.kirigami as Kirigami

import "../code/commands.js" as Commands

Kirigami.FormLayout {
    id: root

    twinFormLayouts: parentLayout
    property alias formLayout: root
    property var configDialog
    property var wallpaperConfiguration

    readonly property string domain: "plasma_wallpaper_org.kde.webbscreen"
    readonly property var activeConfiguration:
        root.wallpaperConfiguration || (root.configDialog ? root.configDialog.wallpaperConfiguration : null)
    readonly property string lastStatusMessage:
        root.activeConfiguration && root.activeConfiguration.LastStatusMessage
            ? String(root.activeConfiguration.LastStatusMessage)
            : ""
    readonly property string lastUpdateLabel: root.timeLabel(
        root.activeConfiguration ? root.activeConfiguration.LastUpdateTime : "")
    readonly property string lastCheckLabel: root.timeLabel(root.lastCheckTime)

    // Either one means the check asked for has been answered.
    readonly property string lastCheckTime:
        root.activeConfiguration ? String(root.activeConfiguration.LastCheckTime || "") : ""
    onLastCheckTimeChanged: root.checkRequested = false
    onLastStatusMessageChanged: root.checkRequested = false
    property bool checkRequested: false

    function timeLabel(value) {
        const raw = String(value || "");
        if (raw.length === 0) {
            return i18nd(root.domain, "Never");
        }
        const parsed = new Date(raw);
        return isNaN(parsed.getTime())
            ? raw
            : parsed.toLocaleString(Qt.locale(), Locale.ShortFormat);
    }
    readonly property int seenCount: {
        const list = root.activeConfiguration ? root.activeConfiguration.SeenIds : null;
        return list && list.length ? list.length : 0;
    }

    property int cacheFileCount: -1
    property double cacheTotalBytes: 0

    function refreshCacheStats() {
        if (!shell.isAvailable()) {
            return;
        }
        shell.run(Commands.cacheStatsCommand(shell.quote, ""), function (result) {
            if (result.code !== 0) {
                return;
            }
            const parts = String(result.stdout || "").trim().split(/\s+/);
            const count = parseInt(parts[0], 10);
            const bytes = parseFloat(parts[1]);
            if (!isNaN(count) && !isNaN(bytes)) {
                root.cacheFileCount = count;
                root.cacheTotalBytes = bytes;
            }
        });
    }

    function formatBytes(bytes) {
        if (bytes < 1024) {
            return i18nd(root.domain, "%1 B", Math.round(bytes));
        }
        if (bytes < 1024 * 1024) {
            return i18nd(root.domain, "%1 KB", (bytes / 1024).toFixed(1));
        }
        return i18nd(root.domain, "%1 MB", (bytes / (1024 * 1024)).toFixed(1));
    }

    property alias cfg_SourceNasaScience: nasaScienceCheck.checked
    property alias cfg_SourceNasaRoman: nasaRomanCheck.checked
    property alias cfg_SourceNasaHubble: nasaHubbleCheck.checked
    property alias cfg_NasaPages: nasaPagesSpin.value
    property alias cfg_SourceEsa: esaCheck.checked
    property alias cfg_SourceJwstApi: jwstCheck.checked
    property alias cfg_JwstApiKey: jwstKeyField.text

    property int cfg_UpdateMode
    property int cfg_UpdateIntervalSeconds
    property int cfg_CheckIntervalMinutes
    property alias cfg_SwitchOnNewImage: switchOnNewCheck.checked
    property int cfg_Selection

    property alias cfg_MaxDownloadMegabytes: maxSizeSpin.value
    property alias cfg_SkipLowResolution: skipLowResCheck.checked
    property alias cfg_MatchScreenResolution: matchScreenCheck.checked
    property alias cfg_PhotographsOnly: photographsOnlyCheck.checked
    property alias cfg_SkipOnMetered: skipMeteredCheck.checked
    property alias cfg_CachedImageCount: cacheCountSpin.value

    property int cfg_FillMode
    property alias cfg_Color: colorButton.color
    property alias cfg_Blur: blurCheck.checked
    property alias cfg_ShowInfoOverlay: overlayCheck.checked
    property alias cfg_ShowInfoDescription: overlayDescriptionCheck.checked
    property alias cfg_ShowInfoInstrument: overlayInstrumentCheck.checked
    property int cfg_InfoOverlayCorner

    function syncCombo(combo, value, fallbackIndex) {
        if (!combo) {
            return;
        }
        const index = combo.indexOfValue(value);
        combo.currentIndex = index >= 0 ? index : fallbackIndex;
    }

    onCfg_UpdateModeChanged: syncCombo(modeCombo, cfg_UpdateMode, 0)
    onCfg_UpdateIntervalSecondsChanged: syncCombo(intervalCombo, cfg_UpdateIntervalSeconds, 8)
    onCfg_CheckIntervalMinutesChanged: syncCombo(checkCombo, cfg_CheckIntervalMinutes, 1)
    onCfg_SelectionChanged: syncCombo(selectionCombo, cfg_Selection, 0)
    onCfg_FillModeChanged: syncCombo(fillModeCombo, cfg_FillMode, 0)
    onCfg_InfoOverlayCornerChanged: syncCombo(cornerCombo, cfg_InfoOverlayCorner, 1)

    /* ------------------------------------------------------------ status */

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        type: Kirigami.MessageType.Error
        visible: root.lastStatusMessage.length > 0
        text: i18nd(root.domain, "Last error: %1", root.lastStatusMessage)
    }

    /* ------------------------------------------------------------ sources */

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18nd(root.domain, "Image sources")
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Use:")
        spacing: Kirigami.Units.smallSpacing

        QQC2.CheckBox {
            id: nasaScienceCheck
            text: i18nd(root.domain, "NASA Science — Webb releases (science.nasa.gov)")
        }

        Kirigami.ContextualHelpButton {
            toolTipText: i18nd(root.domain,
                "STScI's webbtelescope.org has been retired and now redirects here. Every picture of every Webb release, each at its native resolution — the main source.")
        }
    }

    RowLayout {
        spacing: Kirigami.Units.smallSpacing

        QQC2.CheckBox {
            id: nasaRomanCheck
            text: i18nd(root.domain, "NASA Science — Roman releases (science.nasa.gov)")
        }

        Kirigami.ContextualHelpButton {
            toolTipText: i18nd(root.domain,
                "Official wide-field science imagery from the Nancy Grace Roman Space Telescope on science.nasa.gov (STScI).")
        }
    }

    RowLayout {
        spacing: Kirigami.Units.smallSpacing

        QQC2.CheckBox {
            id: nasaHubbleCheck
            text: i18nd(root.domain, "NASA Science — Hubble releases (science.nasa.gov)")
        }

        Kirigami.ContextualHelpButton {
            toolTipText: i18nd(root.domain,
                "Official science imagery from the Hubble Space Telescope on science.nasa.gov (STScI).")
        }
    }

    RowLayout {
        spacing: Kirigami.Units.smallSpacing

        QQC2.CheckBox {
            id: esaCheck
            text: i18nd(root.domain, "ESA/Webb gallery (esawebb.org)")
        }

        Kirigami.ContextualHelpButton {
            toolTipText: i18nd(root.domain,
                "Carries the same joint releases as NASA — duplicates are merged — plus ESA's own Picture of the Month, which only appears here.")
        }
    }

    QQC2.CheckBox {
        id: jwstCheck
        text: i18nd(root.domain, "jwstapi.com (raw MAST previews)")
        enabled: jwstCheck.checked || jwstKeyField.text.trim().length > 0
    }

    QQC2.TextField {
        id: jwstKeyField
        Kirigami.FormData.label: i18nd(root.domain, "jwstapi.com key:")
        Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        placeholderText: i18nd(root.domain, "Required for that source")
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "NASA archive depth:")
        spacing: Kirigami.Units.smallSpacing

        QQC2.SpinBox {
            id: nasaPagesSpin
            from: 1
            to: 5
            textFromValue: (value, locale) => i18ndp(root.domain, "%1 page (up to %2 items)", "%1 pages (up to %2 items)", value, value * 100)
            valueFromText: text => Math.max(1, Math.min(5, parseInt(text.replace(/\D/g, ""), 10) || 2))
        }

        Kirigami.ContextualHelpButton {
            toolTipText: i18nd(root.domain,
                "How many 100-item pages to fetch from each NASA Science source (Webb, Roman, Hubble). Higher values give a larger rotation pool with more variety.")
        }
    }

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        type: Kirigami.MessageType.Warning
        visible: !nasaScienceCheck.checked && !nasaRomanCheck.checked && !nasaHubbleCheck.checked && !esaCheck.checked
                 && !(jwstCheck.checked && jwstKeyField.text.trim().length > 0)
        text: i18nd(root.domain, "Enable at least one image source to fetch new wallpapers.")
    }

    /* ------------------------------------------------------------ updates */

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18nd(root.domain, "When to change wallpaper")
    }

    QQC2.ComboBox {
        id: modeCombo
        Kirigami.FormData.label: i18nd(root.domain, "Mode:")
        textRole: "label"
        valueRole: "value"
        model: [
            { label: i18nd(root.domain, "Rotate on a schedule"), value: 0 },
            { label: i18nd(root.domain, "Only when a new image is published"), value: 1 },
            { label: i18nd(root.domain, "Manually, from the desktop menu"), value: 2 }
        ]
        Component.onCompleted: root.syncCombo(modeCombo, root.cfg_UpdateMode, 0)
        onActivated: root.cfg_UpdateMode = currentValue
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Change every:")
        visible: root.cfg_UpdateMode === 0
        spacing: Kirigami.Units.smallSpacing

        QQC2.ComboBox {
            id: intervalCombo
            textRole: "label"
            valueRole: "value"
            model: [
                { label: i18ndc(root.domain, "@item:inlistbox Very short interval, for trying the wallpaper out", "5 seconds (for testing)"), value: 5 },
                { label: i18nd(root.domain, "30 seconds"), value: 30 },
                { label: i18nd(root.domain, "1 minute"), value: 60 },
                { label: i18nd(root.domain, "5 minutes"), value: 300 },
                { label: i18nd(root.domain, "15 minutes"), value: 900 },
                { label: i18nd(root.domain, "30 minutes"), value: 1800 },
                { label: i18nd(root.domain, "1 hour"), value: 3600 },
                { label: i18nd(root.domain, "3 hours"), value: 10800 },
                { label: i18nd(root.domain, "6 hours"), value: 21600 },
                { label: i18nd(root.domain, "12 hours"), value: 43200 },
                { label: i18nd(root.domain, "1 day"), value: 86400 },
                { label: i18nd(root.domain, "1 week"), value: 604800 }
            ]
            Component.onCompleted: root.syncCombo(intervalCombo, root.cfg_UpdateIntervalSeconds, 8)
            onActivated: root.cfg_UpdateIntervalSeconds = currentValue
        }

        Kirigami.ContextualHelpButton {
            toolTipText: i18nd(root.domain,
                "Rotating moves through the images already fetched, so a short interval costs one download per change and does not re-query the sources. They are polled separately, on the interval below. You can also advance by hand at any time: right click the desktop and pick “Next Wallpaper Image”.")
        }
    }

    QQC2.CheckBox {
        id: switchOnNewCheck
        Kirigami.FormData.label: i18nd(root.domain, "New releases:")
        text: i18nd(root.domain, "Switch as soon as a source publishes a new image")
        // Mode 1 always does; mode 2 never does on its own.
        visible: root.cfg_UpdateMode === 0
    }

    QQC2.ComboBox {
        id: checkCombo
        Kirigami.FormData.label: i18nd(root.domain, "Check for new images every:")
        enabled: root.cfg_UpdateMode !== 2
        textRole: "label"
        valueRole: "value"
        model: [
            { label: i18nd(root.domain, "30 minutes"), value: 30 },
            { label: i18nd(root.domain, "1 hour"), value: 60 },
            { label: i18nd(root.domain, "3 hours"), value: 180 },
            { label: i18nd(root.domain, "6 hours"), value: 360 },
            { label: i18nd(root.domain, "1 day"), value: 1440 }
        ]
        Component.onCompleted: root.syncCombo(checkCombo, root.cfg_CheckIntervalMinutes, 1)
        onActivated: root.cfg_CheckIntervalMinutes = currentValue
    }

    QQC2.ComboBox {
        id: selectionCombo
        Kirigami.FormData.label: i18nd(root.domain, "Pick:")
        textRole: "label"
        valueRole: "value"
        model: [
            { label: i18nd(root.domain, "Most recent image not shown yet"), value: 0 },
            { label: i18nd(root.domain, "A random image"), value: 1 },
            { label: i18nd(root.domain, "Always the most recent image"), value: 2 }
        ]
        Component.onCompleted: root.syncCombo(selectionCombo, root.cfg_Selection, 0)
        onActivated: root.cfg_Selection = currentValue
    }

    /* ------------------------------------------------------------ downloads */

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18nd(root.domain, "Downloads")
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Largest variant to download:")
        spacing: Kirigami.Units.smallSpacing

        QQC2.SpinBox {
            id: maxSizeSpin
            from: 1
            to: 500
            stepSize: 5
            textFromValue: (value, locale) => i18nd(root.domain, "%1 MB", value)
            valueFromText: text => parseInt(text.replace(/\D/g, ""), 10) || 25
        }

        Kirigami.ContextualHelpButton {
            toolTipText: i18nd(root.domain,
                "A ceiling, not a target: no variant larger than this is ever fetched. What normally decides the size is the screen — see below.")
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Quality:")
        spacing: Kirigami.Units.smallSpacing

        QQC2.CheckBox {
            id: skipLowResCheck
            text: i18nd(root.domain, "Only use images at least as large as the screen")
        }

        Kirigami.ContextualHelpButton {
            toolTipText: i18nd(root.domain,
                "Keeps pictures from being enlarged. With “Scaled and cropped” or “Scaled” a picture must be both as wide and as tall as your screen in physical pixels; with the other positionings, reaching either edge is enough. Sizes the sources state are checked before downloading, and every downloaded file is measured as well. Turning this off lets small images through, upscaled.")
        }
    }

    RowLayout {
        spacing: Kirigami.Units.smallSpacing

        QQC2.CheckBox {
            id: matchScreenCheck
            text: i18nd(root.domain, "Download no more than the screen can show")
        }

        Kirigami.ContextualHelpButton {
            toolTipText: i18nd(root.domain,
                "Off by default: the largest variant within the budget is downloaded, which is also the file “Save a Copy to Pictures” hands you. Turning this on asks each source for the smallest size that still covers your screen — on a 1920-wide screen a typical release is then 5 MB instead of 22 MB and takes a third of the CPU to decode. The wallpaper itself looks the same either way, since it is drawn at screen resolution regardless.")
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Subjects:")
        spacing: Kirigami.Units.smallSpacing

        QQC2.CheckBox {
            id: photographsOnlyCheck
            text: i18nd(root.domain, "Only real photographs")
        }

        Kirigami.ContextualHelpButton {
            toolTipText: i18nd(root.domain,
                "Leaves out artist concepts, illustrations, infographics, graphics, diagrams, spectra, compass and annotated versions, side-by-side comparisons and the odd press photo of the observatory itself, keeping the actual telescope imagery. science.nasa.gov classifies each picture itself; for ESA the Graphics category feed plus titles and captions are checked — “(artist’s concept)”, “An illustration of…”, “transmission spectrum”.")
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Metered networks:")
        spacing: Kirigami.Units.smallSpacing

        QQC2.CheckBox {
            id: skipMeteredCheck
            text: i18nd(root.domain, "Pause automatic downloads on metered connections")
            enabled: shell.available
        }

        Kirigami.ContextualHelpButton {
            toolTipText: i18nd(root.domain,
                "Checks NetworkManager before automatic polls and rotations, skipping downloads on mobile hotspots or metered links. Manual switches from the desktop menu still work.")
        }
    }

    QQC2.SpinBox {
        id: cacheCountSpin
        Kirigami.FormData.label: i18nd(root.domain, "Keep on disk:")
        enabled: shell.available
        from: 1
        to: 200
        textFromValue: (value, locale) => i18ndp(root.domain, "%1 image", "%1 images", value)
        valueFromText: text => parseInt(text.replace(/\D/g, ""), 10) || 20
    }

    /* ------------------------------------------------------------ appearance */

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18nd(root.domain, "Appearance")
    }

    QQC2.ComboBox {
        id: fillModeCombo
        Kirigami.FormData.label: i18ndc(root.domain, "@label:listbox", "Positioning:")
        textRole: "label"
        valueRole: "value"
        model: [
            { label: i18ndc(root.domain, "@item:inlistbox", "Scaled and cropped"), value: Image.PreserveAspectCrop },
            { label: i18ndc(root.domain, "@item:inlistbox", "Scaled"), value: Image.Stretch },
            { label: i18ndc(root.domain, "@item:inlistbox", "Scaled, keep proportions"), value: Image.PreserveAspectFit },
            { label: i18ndc(root.domain, "@item:inlistbox", "Centered"), value: Image.Pad },
            { label: i18ndc(root.domain, "@item:inlistbox", "Tiled"), value: Image.Tile }
        ]
        Component.onCompleted: root.syncCombo(fillModeCombo, root.cfg_FillMode, 0)
        onActivated: root.cfg_FillMode = currentValue
    }

    QQC2.CheckBox {
        id: blurCheck
        Kirigami.FormData.label: i18nd(root.domain, "Background:")
        text: i18nd(root.domain, "Fill empty areas with a blurred copy")
        enabled: root.cfg_FillMode === Image.PreserveAspectFit || root.cfg_FillMode === Image.Pad
    }

    KQC.ColorButton {
        id: colorButton
        Kirigami.FormData.label: i18ndc(root.domain, "@label:chooser", "Background color:")
        dialogTitle: i18ndc(root.domain, "@title:window", "Select Background Color")
    }

    QQC2.CheckBox {
        id: overlayCheck
        Kirigami.FormData.label: i18nd(root.domain, "Caption:")
        text: i18nd(root.domain, "Show the image title and credit on the desktop")
    }

    QQC2.CheckBox {
        id: overlayDescriptionCheck
        text: i18nd(root.domain, "Include a short description of the subject")
        enabled: overlayCheck.checked
    }

    QQC2.CheckBox {
        id: overlayInstrumentCheck
        text: i18nd(root.domain, "Include the telescope instrument (e.g. NIRCam, MIRI, WFC3)")
        enabled: overlayCheck.checked
    }

    QQC2.ComboBox {
        id: cornerCombo
        Kirigami.FormData.label: i18nd(root.domain, "Caption position:")
        visible: overlayCheck.checked
        textRole: "label"
        valueRole: "value"
        model: [
            { label: i18nd(root.domain, "Bottom left"), value: 0 },
            { label: i18nd(root.domain, "Bottom right"), value: 1 },
            { label: i18nd(root.domain, "Top left"), value: 2 },
            { label: i18nd(root.domain, "Top right"), value: 3 }
        ]
        Component.onCompleted: root.syncCombo(cornerCombo, root.cfg_InfoOverlayCorner, 1)
        onActivated: root.cfg_InfoOverlayCorner = currentValue
    }

    /* ------------------------------------------------------------ maintenance */

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18nd(root.domain, "Status & cache")
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Last updated:")
        spacing: Kirigami.Units.smallSpacing

        QQC2.Label {
            text: root.lastUpdateLabel
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Last checked:")
        spacing: Kirigami.Units.smallSpacing

        QQC2.Label {
            text: root.checkRequested ? i18nd(root.domain, "Refresh requested…") : root.lastCheckLabel
        }

        QQC2.Button {
            text: i18nd(root.domain, "Check Now")
            icon.name: "view-refresh-symbolic"
            enabled: root.activeConfiguration !== null
            onClicked: {
                if (root.activeConfiguration) {
                    const prev = parseInt(root.activeConfiguration.RefreshRequested, 10) || 0;
                    root.checkRequested = true;
                    root.activeConfiguration.RefreshRequested = prev + 1;
                }
            }
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Seen history:")
        spacing: Kirigami.Units.smallSpacing

        QQC2.Label {
            id: seenLabel
            property string statusOverride: ""
            text: statusOverride.length > 0
                ? statusOverride
                : i18ndp(root.domain, "%1 image shown", "%1 images shown", root.seenCount)
        }

        QQC2.Button {
            text: i18nd(root.domain, "Reset History")
            icon.name: "edit-undo-symbolic"
            enabled: root.activeConfiguration !== null && root.seenCount > 0
            onClicked: {
                if (root.activeConfiguration) {
                    root.activeConfiguration.SeenIds = [];
                    root.activeConfiguration.History = "[]";
                    root.activeConfiguration.HistoryIndex = -1;
                    seenLabel.statusOverride = i18nd(root.domain, "History cleared");
                }
            }
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Downloaded images:")
        spacing: Kirigami.Units.smallSpacing

        QQC2.Label {
            id: cacheLabel
            property string statusOverride: ""
            text: {
                if (statusOverride.length > 0) {
                    return statusOverride;
                }
                if (!shell.available) {
                    return i18nd(root.domain, "Local disk cache unavailable (streaming directly)");
                }
                if (root.cacheFileCount === 0) {
                    return i18nd(root.domain, "Empty (~/.cache/webbscreen)");
                }
                if (root.cacheFileCount > 0) {
                    return i18ndp(root.domain,
                                  "%1 image (%2) in ~/.cache/webbscreen",
                                  "%1 images (%2) in ~/.cache/webbscreen",
                                  root.cacheFileCount,
                                  root.formatBytes(root.cacheTotalBytes));
                }
                return i18nd(root.domain, "Stored in ~/.cache/webbscreen");
            }
        }

        QQC2.Button {
            text: i18nd(root.domain, "Empty Cache")
            icon.name: "edit-clear-all-symbolic"
            enabled: shell.available
            onClicked: {
                shell.run(Commands.clearCacheCommand(), function (result) {
                    if (result.code === 0) {
                        root.refreshCacheStats();
                        cacheLabel.statusOverride = i18nd(root.domain, "Cache emptied (images on screen are kept)");
                    } else {
                        cacheLabel.statusOverride = i18nd(root.domain, "Could not empty the cache");
                    }
                });
            }
        }
    }

    Shell {
        id: shell
        visible: false
        onAvailableChanged: if (available) root.refreshCacheStats()
    }

    Component.onCompleted: root.refreshCacheStats()
}
