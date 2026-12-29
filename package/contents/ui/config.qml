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

    /// True while a setting that decides which images are fetched differs from
    /// the one in use: "Check Now" would answer for the old one.
    readonly property bool applyPending: {
        const active = root.activeConfiguration;
        return !!active && (active.SourceNasaScience !== root.cfg_SourceNasaScience
            || active.SourceNasaRoman !== root.cfg_SourceNasaRoman
            || active.SourceNasaHubble !== root.cfg_SourceNasaHubble
            || active.SourceEsa !== root.cfg_SourceEsa
            || active.UpdateMode !== root.cfg_UpdateMode
            || active.Selection !== root.cfg_Selection
            || active.MatchScreenResolution !== root.cfg_MatchScreenResolution
            || active.PhotographsOnly !== root.cfg_PhotographsOnly
            || active.FillMode !== root.cfg_FillMode);
    }

    /// One width for every list, wide enough for the longest entry.
    readonly property real fieldWidth: Math.ceil(Math.max(
        modeCombo.implicitWidth, selectionCombo.implicitWidth, fillModeCombo.implicitWidth,
        2 * Math.max(captionCombo.implicitWidth, cornerCombo.implicitWidth) + Kirigami.Units.smallSpacing))

    /// Whether the picture can leave part of the screen uncovered.
    readonly property bool leavesGaps:
        root.cfg_FillMode === Image.PreserveAspectFit || root.cfg_FillMode === Image.Pad
    /// 0 no caption, 1 title and credit, 2 everything
    readonly property int captionLevel:
        !root.cfg_ShowInfoOverlay ? 0 : root.cfg_ShowInfoDescription ? 2 : 1
    onCaptionLevelChanged: syncCombo(captionCombo, captionLevel, 2)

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
    property alias cfg_SourceEsa: esaCheck.checked

    property int cfg_UpdateMode
    property int cfg_UpdateIntervalSeconds
    property alias cfg_SwitchOnNewImage: switchOnNewCheck.checked
    property int cfg_Selection

    property bool cfg_MatchScreenResolution
    property alias cfg_PhotographsOnly: photographsOnlyCheck.checked
    property alias cfg_SkipOnMetered: skipMeteredCheck.checked
    property alias cfg_CachedImageCount: cacheCountSpin.value

    property int cfg_FillMode
    property alias cfg_Color: colorButton.color
    property alias cfg_Blur: blurCheck.checked
    property bool cfg_ShowInfoOverlay
    property bool cfg_ShowInfoDescription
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
    onCfg_MatchScreenResolutionChanged: syncCombo(qualityCombo, cfg_MatchScreenResolution, 0)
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

    /* ------------------------------------------------------------ images */

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18nd(root.domain, "Images")
    }

    GridLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Sources:")
        Kirigami.FormData.labelAlignment: Qt.AlignTop
        columns: 2
        columnSpacing: Kirigami.Units.smallSpacing * 2
        rowSpacing: Kirigami.Units.smallSpacing * 2

        // Telescope names are proper nouns: nothing to translate.
        SourceCard {
            id: nasaScienceCheck
            picture: "webb.jpg"
            text: "James Webb"
            publisher: "NASA · science.nasa.gov"
            description: i18nd(root.domain,
                "STScI's webbtelescope.org has been retired and now redirects here. Every picture of every Webb release, each at its native resolution — the main source.")
        }

        SourceCard {
            id: nasaHubbleCheck
            picture: "hubble.jpg"
            text: "Hubble"
            publisher: "NASA · science.nasa.gov"
            description: i18nd(root.domain,
                "Official science imagery from the Hubble Space Telescope on science.nasa.gov (STScI).")
        }

        SourceCard {
            id: nasaRomanCheck
            picture: "roman.jpg"
            text: "Nancy Grace Roman"
            publisher: "NASA · science.nasa.gov"
            description: i18nd(root.domain,
                "Official wide-field science imagery from the Nancy Grace Roman Space Telescope on science.nasa.gov (STScI).")
        }

        SourceCard {
            id: esaCheck
            picture: "esa.jpg"
            text: i18nd(root.domain, "ESA Picture of the Month")
            publisher: "James Webb · esawebb.org"
            description: i18nd(root.domain,
                "Carries the same joint releases as NASA — duplicates are merged — plus ESA's own Picture of the Month, which only appears here.")
        }
    }

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        type: Kirigami.MessageType.Warning
        visible: !nasaScienceCheck.checked && !nasaRomanCheck.checked && !nasaHubbleCheck.checked && !esaCheck.checked
        text: i18nd(root.domain, "Enable at least one image source to fetch new wallpapers.")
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
        Kirigami.FormData.label: i18nd(root.domain, "Quality:")
        spacing: Kirigami.Units.smallSpacing

        QQC2.ComboBox {
            id: qualityCombo
            Layout.preferredWidth: root.fieldWidth
            textRole: "label"
            valueRole: "value"
            model: [
                { label: i18nd(root.domain, "Best"), value: false },
                { label: i18nd(root.domain, "Save data"), value: true }
            ]
            Component.onCompleted: root.syncCombo(qualityCombo, root.cfg_MatchScreenResolution, 0)
            onActivated: root.cfg_MatchScreenResolution = currentValue
        }

        Kirigami.ContextualHelpButton {
            toolTipText: i18nd(root.domain,
                "“Best” downloads the original when it is within 25 MB, otherwise the largest version that is; it is also the file “Save a Copy to Pictures” hands you. “Save data” downloads just enough to cover your screen, often a quarter of the size, though a few pictures come out softer. Either way, pictures too small for the screen are skipped, and so are those so tall or so wide that less than a third would be visible.")
        }
    }

    /* ------------------------------------------------------------ updates */

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18nd(root.domain, "When to change wallpaper")
    }

    QQC2.ComboBox {
        id: modeCombo
        Layout.preferredWidth: root.fieldWidth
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
            Layout.preferredWidth: root.fieldWidth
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
                "Rotating moves through the images already fetched, so a short interval costs one download per change and does not re-query the sources. They are checked for new releases separately, every three hours. You can also advance by hand at any time: right click the desktop and pick “Next Wallpaper Image”.")
        }
    }

    QQC2.ComboBox {
        id: selectionCombo
        Layout.preferredWidth: root.fieldWidth
        Kirigami.FormData.label: i18nd(root.domain, "Next image:")
        // Mode 1 shows whatever comes out: there is nothing to pick from.
        visible: root.cfg_UpdateMode !== 1
        textRole: "label"
        valueRole: "value"
        model: [
            { label: i18nd(root.domain, "Most recent image not shown yet"), value: 0 },
            { label: i18nd(root.domain, "A random image"), value: 1 }
        ]
        Component.onCompleted: root.syncCombo(selectionCombo, root.cfg_Selection, 0)
        onActivated: root.cfg_Selection = currentValue
    }

    QQC2.CheckBox {
        id: switchOnNewCheck
        Kirigami.FormData.label: i18nd(root.domain, "New releases:")
        text: i18nd(root.domain, "Switch as soon as a source publishes a new image")
        // Mode 1 always does; mode 2 never does on its own.
        visible: root.cfg_UpdateMode === 0
    }

    /* ------------------------------------------------------------ appearance */

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18nd(root.domain, "Appearance")
    }

    QQC2.ComboBox {
        id: fillModeCombo
        Layout.preferredWidth: root.fieldWidth
        Kirigami.FormData.label: i18ndc(root.domain, "@label:listbox", "Positioning:")
        textRole: "label"
        valueRole: "value"
        model: [
            { label: i18ndc(root.domain, "@item:inlistbox", "Scaled and cropped"), value: Image.PreserveAspectCrop },
            { label: i18ndc(root.domain, "@item:inlistbox", "Scaled, keep proportions"), value: Image.PreserveAspectFit },
            { label: i18ndc(root.domain, "@item:inlistbox", "Centered"), value: Image.Pad }
        ]
        Component.onCompleted: root.syncCombo(fillModeCombo, root.cfg_FillMode, 0)
        onActivated: root.cfg_FillMode = currentValue
    }

    QQC2.CheckBox {
        id: blurCheck
        Kirigami.FormData.label: i18nd(root.domain, "Background:")
        text: i18nd(root.domain, "Fill empty areas with a blurred copy")
        visible: root.leavesGaps
    }

    KQC.ColorButton {
        id: colorButton
        visible: root.leavesGaps && !blurCheck.checked
        Kirigami.FormData.label: i18ndc(root.domain, "@label:chooser", "Background color:")
        dialogTitle: i18ndc(root.domain, "@title:window", "Select Background Color")
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Caption:")
        spacing: Kirigami.Units.smallSpacing

        QQC2.ComboBox {
            id: captionCombo
            Accessible.name: i18nd(root.domain, "Caption")
            Layout.preferredWidth: (root.fieldWidth - Kirigami.Units.smallSpacing) / 2
            textRole: "label"
            valueRole: "value"
            model: [
                { label: i18nd(root.domain, "None"), value: 0 },
                { label: i18nd(root.domain, "Title and credit"), value: 1 },
                { label: i18nd(root.domain, "Full details"), value: 2 }
            ]
            Component.onCompleted: root.syncCombo(captionCombo, root.captionLevel, 2)
            onActivated: {
                const level = currentValue; // the first assignment below syncs the combo
                root.cfg_ShowInfoDescription = level === 2;
                root.cfg_ShowInfoOverlay = level > 0;
            }
        }

        QQC2.ComboBox {
            id: cornerCombo
            Layout.preferredWidth: (root.fieldWidth - Kirigami.Units.smallSpacing) / 2
            Accessible.name: i18nd(root.domain, "Caption position")
            visible: root.cfg_ShowInfoOverlay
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
    }

    /* ------------------------------------------------------------ advanced */

    QQC2.Button {
        id: advancedButton
        Layout.topMargin: Kirigami.Units.largeSpacing * 2
        text: i18nd(root.domain, "Advanced")
        icon.name: checked ? "arrow-down-symbolic" : (Qt.application.layoutDirection === Qt.RightToLeft ? "arrow-left-symbolic" : "arrow-right-symbolic")
        flat: true
        checkable: true
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Last checked:")
        visible: advancedButton.checked
        spacing: Kirigami.Units.smallSpacing

        QQC2.Label {
            text: root.checkRequested ? i18nd(root.domain, "Refresh requested…") : root.lastCheckLabel
        }

        QQC2.Button {
            text: i18nd(root.domain, "Check Now")
            icon.name: "view-refresh-symbolic"
            enabled: root.activeConfiguration !== null && !root.applyPending
            onClicked: {
                if (root.activeConfiguration) {
                    const prev = parseInt(root.activeConfiguration.RefreshRequested, 10) || 0;
                    root.checkRequested = true;
                    root.activeConfiguration.RefreshRequested = prev + 1;
                }
            }
        }

        QQC2.Label {
            visible: root.applyPending
            text: i18nd(root.domain, "Apply your changes first")
            opacity: 0.7
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Metered networks:")
        visible: advancedButton.checked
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
        visible: advancedButton.checked
        enabled: shell.available
        from: 1
        to: 200
        textFromValue: (value, locale) => i18ndp(root.domain, "%1 image", "%1 images", value)
        valueFromText: text => parseInt(text.replace(/\D/g, ""), 10) || 20
    }

    RowLayout {
        Kirigami.FormData.label: i18nd(root.domain, "Seen history:")
        visible: advancedButton.checked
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
        visible: advancedButton.checked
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
