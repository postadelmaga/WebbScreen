/*
 * WebbScreen — an image source in the settings, as a picture to switch on or off.
 * SPDX-FileCopyrightText: 2026 postadelmaga
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T

import org.kde.kirigami as Kirigami

T.CheckBox {
    id: card

    /// File name of the sample picture in sources/.
    required property string picture
    /// Who publishes the images, under the name.
    required property string publisher
    property string description

    implicitWidth: Kirigami.Units.gridUnit * 13
    implicitHeight: Math.round(implicitWidth * 0.45)
    Layout.fillWidth: true
    Layout.maximumWidth: Kirigami.Units.gridUnit * 16

    hoverEnabled: true
    Accessible.name: card.text + ", " + card.publisher
    Accessible.description: card.description

    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.View

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }

    T.ToolTip.text: card.description
    T.ToolTip.visible: card.description.length > 0 && (card.hovered || card.visualFocus)
    T.ToolTip.delay: Kirigami.Units.toolTipDelay

    background: Kirigami.ShadowedImage {
        source: Qt.resolvedUrl("sources/" + card.picture)
        fillMode: Image.PreserveAspectCrop
        radius: Kirigami.Units.cornerRadius
        color: "black"
        // Off reads as "lights out", without hiding which source it is.
        opacity: card.checked ? 1 : card.hovered ? 0.6 : 0.4

        Behavior on opacity {
            NumberAnimation { duration: Kirigami.Units.shortDuration }
        }
    }

    indicator: Rectangle {
        x: card.mirrored ? Kirigami.Units.smallSpacing * 2 : card.width - width - Kirigami.Units.smallSpacing * 2
        y: Kirigami.Units.smallSpacing * 2
        z: 1
        width: Kirigami.Units.iconSizes.smallMedium
        height: width
        radius: width / 2
        color: card.checked ? Kirigami.Theme.highlightColor : Qt.rgba(0, 0, 0, 0.45)
        border.width: card.checked ? 0 : 1
        border.color: Qt.rgba(1, 1, 1, 0.8)

        Kirigami.Icon {
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.small
            height: width
            visible: card.checked
            source: "checkmark-symbolic"
            isMask: true
            color: Kirigami.Theme.highlightedTextColor
        }
    }

    contentItem: Item {
        // Keeps the text readable whatever the picture has underneath.
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Math.min(parent.height, labels.height + Kirigami.Units.gridUnit * 2)
            bottomLeftRadius: Kirigami.Units.cornerRadius
            bottomRightRadius: Kirigami.Units.cornerRadius
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.55; color: Qt.rgba(0, 0, 0, 0.6) }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.8) }
            }
        }

        Column {
            id: labels
            anchors {
                left: parent.left; right: parent.right; bottom: parent.bottom
                margins: Kirigami.Units.smallSpacing * 2
            }

            Text {
                width: parent.width
                text: card.text
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: "white"
                font.family: card.font.family
                font.pointSize: card.font.pointSize * 1.2
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                text: card.publisher
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Qt.rgba(1, 1, 1, 0.85)
                font.family: card.font.family
                font.pointSize: card.font.pointSize * 0.9
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: Kirigami.Units.cornerRadius
            color: "transparent"
            border.width: card.checked || card.visualFocus ? 2 : 1
            border.color: card.checked || card.visualFocus
                ? Kirigami.Theme.highlightColor
                : Qt.alpha(Kirigami.Theme.textColor, 0.3)
        }
    }
}
