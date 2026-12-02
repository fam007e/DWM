import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.core
import qs.syspill

pragma ComponentBehavior: Bound

// qmllint disable uncreatable-type
PanelWindow {
    id: root

    signal popupRequested(var panelWindow, string popupId)
    function updateCenterAnchorX() {
        const point = updateCenterIndicator.mapToGlobal(updateCenterIndicator.width / 2, 0);
        const screenX = root.screen && root.screen.x !== undefined ? root.screen.x : 0;
        return point.x - screenX;
    }

    function batteryIcon(percent, status) {
        if (status.toLowerCase() === "charging") {
            return "󰂄";
        }

        if (percent >= 90) return "󰁹";
        if (percent >= 80) return "󰂂";
        if (percent >= 70) return "󰂁";
        if (percent >= 60) return "󰂀";
        if (percent >= 50) return "󰁿";
        if (percent >= 40) return "󰁾";
        if (percent >= 30) return "󰁽";
        if (percent >= 20) return "󰁼";
        if (percent >= 10) return "󰁻";
        return "󰂎";
    }

    function batteryColor(percent, status) {
        if (status.toLowerCase() === "charging") return Theme.success;
        if (percent <= 10) return Theme.danger;
        if (percent <= 20) return Theme.warning;
        return Theme.textStrong;
    }

    function networkIcon(statusText, wifiNetworks) {
        if (!statusText || statusText.indexOf("offline") >= 0 || statusText.indexOf("unavailable") >= 0) {
            return "󰤭";
        }
        if (statusText.indexOf("NET ") === 0) {
            const dev = statusText.substring(4).trim();
            if (dev.indexOf("wl") === 0 || dev.indexOf("wifi") === 0) {
                // Find signal strength if available
                let activeSignal = -1;
                if (wifiNetworks && wifiNetworks.length > 0) {
                    for (let i = 0; i < wifiNetworks.length; i++) {
                        if (wifiNetworks[i].active) {
                            activeSignal = parseInt(wifiNetworks[i].signal, 10);
                            break;
                        }
                    }
                }
                if (activeSignal >= 80) return "󰤨";
                if (activeSignal >= 60) return "󰤥";
                if (activeSignal >= 40) return "󰤢";
                if (activeSignal >= 20) return "󰤟";
                if (activeSignal >= 0) return "󰤯";
                return "󰤨";
            }
            if (dev.indexOf("en") === 0 || dev.indexOf("eth") === 0) {
                return "󰈀";
            }
        }
        return "󰤨";
    }

    required property var state
    required property var clock
    required property var updateCenterModel
    required property var networkModel
    required property var controlsModel
    required property var bluetoothModel
    required property var controlCenterModel
    required property var panelSettingsModel
    required property var powerModel
    required property var powerMenuModel
    required property var weatherModel
    required property var sysPillModel
    required property bool primaryPanel
    property bool recordingActive: false

    implicitHeight: Theme.panelHeight
    color: Theme.barBackground
    exclusiveZone: Theme.panelHeight
    aboveWindows: root.state.fullscreenMonitorIndexes.indexOf(
        root.state.screenIndex(root.screen)) === -1

    anchors {
        top: true
        left: true
        right: true
    }

    Rectangle {
        id: island

        anchors.fill: parent
        anchors.leftMargin: Theme.panelEdgeMargin
        anchors.rightMargin: Theme.panelEdgeMargin
        anchors.topMargin: Theme.panelMargin
        anchors.bottomMargin: Theme.panelMargin
        opacity: 1.0
        color: Theme.barBackground
        border.color: Theme.border
        border.width: Theme.pillBorderWidth
        radius: Theme.barRadius

        PillShadow { cornerRadius: island.radius }

        MouseArea {
            anchors.fill: parent
            onClicked: root.popupRequested(root, "")
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.panelGap
            anchors.rightMargin: Theme.panelGap
            spacing: Theme.panelGap

            Item {
                id: leftSection
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0

                RowLayout {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height
                    spacing: Theme.panelGap

                    LogoButton {
                        id: logoButton
                        onActivated: {
                            root.popupRequested(root, "controlcenter");
                            root.controlCenterModel.toggle();
                        }
                    }

                    PanelPill {
                        id: workspacesPill
                        visible: root.panelSettingsModel.widgetEnabled("workspaces")
                        Layout.preferredWidth: workspaceRow.implicitWidth + 8
                        Layout.preferredHeight: Theme.pillHeight

                        RowLayout {
                            id: workspaceRow

                            anchors.centerIn: parent
                            spacing: 1

                            Repeater {
                                model: root.state.workspaceIndexes(root.screen)

                                delegate: WorkspaceButton {
                                    required property int modelData

                                    label: root.state.workspaceNames[modelData]
                                    selected: modelData === root.state.currentWorkspaceForScreen(root.screen)
                                    occupied: root.state.workspaceOccupied(modelData)
                                    onClicked: root.state.switchWorkspaceForScreen(root.screen, modelData)
                                }
                            }
                        }
                    }

                    PanelPill {
                        id: activeTitlePill
                        readonly property string displayTitle: root.state.activeWindowTitle.replace(/^[|\s]+/, "")
                        visible: displayTitle.trim().length > 0

                        readonly property real maxAvailableWidth: Math.max(0, leftSection.width
                            - (logoButton.visible ? logoButton.width + Theme.panelGap : 0)
                            - (workspacesPill.visible ? workspacesPill.width + Theme.panelGap : 0))

                        Layout.preferredWidth: Math.min(activeTitle.implicitWidth + Theme.pillHorizontalPadding * 2, maxAvailableWidth)
                        Layout.preferredHeight: Theme.pillHeight
                        hovered: activeTitleMouse.containsMouse

                        UiText {
                            id: activeTitle
                            anchors.fill: parent
                            anchors.leftMargin: Theme.pillHorizontalPadding
                            anchors.rightMargin: Theme.pillHorizontalPadding
                            text: activeTitlePill.displayTitle
                            color: Theme.text
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                        }

                        MouseArea {
                            id: activeTitleMouse
                            anchors.fill: parent
                            hoverEnabled: true
                        }
                    }

                }
            }

            PanelPill {
                Layout.preferredWidth: clockLabel.implicitWidth + Theme.pillHorizontalPadding * 2
                Layout.preferredHeight: Theme.pillHeight
                hovered: clockMouse.containsMouse
                active: root.clock.calendarVisible

                UiText {
                    id: clockLabel

                    anchors.centerIn: parent
                    text: root.clock.panelText
                    color: Theme.textStrong
                    font.bold: true
                }

                MouseArea {
                    id: clockMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton) {
                            root.clock.toggleTimeFormat();
                        } else {
                            root.popupRequested(root, "calendar");
                            root.clock.toggleCalendar();
                        }
                    }
                }
            }

            // Weather Pill next to Clock
            PanelPill {
                Layout.preferredWidth: weatherRow.implicitWidth + Theme.pillHorizontalPadding * 2
                Layout.preferredHeight: Theme.pillHeight
                hovered: weatherMouse.containsMouse
                active: root.weatherModel.visible

                RowLayout {
                    id: weatherRow
                    anchors.centerIn: parent
                    spacing: 4

                    IconText {
                        text: root.weatherModel.icon
                        color: Theme.accent
                        font.pixelSize: Theme.barIconFontSize
                    }

                    UiText {
                        text: root.weatherModel.temp !== "--" ? root.weatherModel.temp + "°" : "--"
                        color: Theme.textStrong
                        font.bold: true
                        font.pixelSize: Theme.panelFontSize
                    }
                }

                MouseArea {
                    id: weatherMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton) {
                            root.weatherModel.refresh(true);
                        } else {
                            root.popupRequested(root, "weather");
                            root.weatherModel.toggle();
                        }
                    }
                }
            }

            ShellButton {
                id: updateCenterIndicator
                objectName: "updateCenterIndicator"
                flat: true
                visible: root.updateCenterModel.shouldShow()
                leadingLabel: "󰚰"
                leadingLabelPixelSize: Theme.barIconFontSize
                label: root.updateCenterModel.totalUpdates > 0
                    ? root.updateCenterModel.totalUpdates.toString() : ""
                labelSpacing: 4
                accessibleDescription: root.updateCenterModel.totalUpdates > 0
                    ? root.updateCenterModel.totalUpdates.toString() + " updates available"
                    : "Updates are current"
                onActivated: root.popupRequested(root, "updatecenter")
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0

                RowLayout {
                    anchors.fill: parent
                    spacing: Theme.panelGap

                    Item { Layout.fillWidth: true }

                    Repeater {
                        model: root.state.statusSegments

                        delegate: PanelPill {
                            required property string modelData
                            Layout.preferredWidth: statusLabel.implicitWidth + Theme.pillHorizontalPadding * 2
                            Layout.preferredHeight: Theme.pillHeight
                            outlined: true

                            UiText {
                                id: statusLabel
                                anchors.centerIn: parent
                                text: parent.modelData
                                color: Theme.readableText(Theme.text, Theme.controlNormalFill)
                            }
                        }
                    }

                    // Taskbar icons for open windows are hidden; the system tray below is unaffected.
                    RunningAppsArea { desktopState: root.state; visible: false }

                    Loader {
                        active: root.primaryPanel
                        sourceComponent: TrayArea {}
                    }

                    PanelPill {
                        id: recordingPill
                        visible: root.recordingActive
                        Layout.preferredWidth: recRow.implicitWidth + Theme.pillHorizontalPadding * 2
                        Layout.preferredHeight: Theme.pillHeight
                        outlined: true
                        hovered: recMouse.containsMouse

                        RowLayout {
                            id: recRow
                            anchors.centerIn: parent
                            spacing: Theme.compactSpacing

                            Rectangle {
                                id: recDot
                                width: 8
                                height: 8
                                radius: 4
                                color: Theme.danger

                                SequentialAnimation on opacity {
                                    running: root.recordingActive
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 1.0; to: 0.25; duration: 700; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 0.25; to: 1.0; duration: 700; easing.type: Easing.InOutSine }
                                }
                            }

                            UiText {
                                text: "REC"
                                color: Theme.danger
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: recMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Quickshell.execDetached([
                                    "sh",
                                    "-c",
                                    "\"$HOME/.local/share/dwm/scripts/dwm-record\" stop"
                                ]);
                            }
                        }
                    }

                    SysPillBar {
                        id: sysPillBar
                        sysPillModel: root.sysPillModel
                        onPopupRequested: root.popupRequested(root, "syspill")
                    }

                    PanelPill {
                        visible: root.panelSettingsModel.widgetEnabled("network")
                        Layout.preferredWidth: networkRow.implicitWidth + Theme.networkWidgetHorizontalPadding * 2
                        Layout.preferredHeight: Theme.compactWidgetSize
                        active: root.networkModel.visible
                        hovered: networkMouse.containsMouse

                        RowLayout {
                            id: networkRow
                            anchors.centerIn: parent
                            spacing: Theme.compactSpacing

                            IconText {
                                text: root.networkIcon(root.networkModel.statusText, root.networkModel.wifiNetworks)
                                color: root.networkModel.statusText.indexOf("offline") >= 0
                                    || root.networkModel.statusText.indexOf("unavailable") >= 0
                                    ? Theme.menuMutedText : Theme.accent
                                font.pixelSize: Theme.barIconFontSize
                            }
                        }

                        MouseArea {
                            id: networkMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    root.networkModel.refresh(true);
                                } else {
                                    root.popupRequested(root, "network");
                                    root.networkModel.toggle();
                                }
                            }
                        }
                    }

                    PanelPill {
                        visible: root.panelSettingsModel.widgetEnabled("bluetooth")
                        Layout.preferredWidth: bluetoothRow.implicitWidth + Theme.compactWidgetHorizontalPadding * 2
                        Layout.preferredHeight: Theme.compactWidgetSize
                        active: root.bluetoothModel.visible
                        hovered: bluetoothMouse.containsMouse

                        RowLayout {
                            id: bluetoothRow
                            anchors.centerIn: parent
                            spacing: Theme.compactSpacing

                            IconText {
                                text: root.bluetoothModel.icon
                                color: !root.bluetoothModel.powered ? Theme.menuMutedText
                                    : (root.bluetoothModel.connected ? Theme.accent : Theme.textStrong)
                                font.pixelSize: Theme.barIconFontSize
                            }
                        }

                        MouseArea {
                            id: bluetoothMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    if (root.bluetoothModel.available && root.bluetoothModel.actionsAvailable) {
                                        root.bluetoothModel.action("bluetooth-power", [root.bluetoothModel.powered ? "off" : "on"]);
                                    }
                                } else {
                                    root.popupRequested(root, "bluetooth");
                                    root.bluetoothModel.toggle();
                                }
                            }
                        }
                    }

                    PanelPill {
                        visible: root.panelSettingsModel.widgetEnabled("volume")
                        Layout.preferredWidth: volumeRow.implicitWidth + Theme.compactWidgetHorizontalPadding * 2
                        Layout.preferredHeight: Theme.compactWidgetSize
                        active: root.controlsModel.visible
                        hovered: controlsMouse.containsMouse

                        RowLayout {
                            id: volumeRow
                            anchors.centerIn: parent
                            spacing: Theme.compactSpacing

                            IconText {
                                text: root.controlsModel.volumeMuted ? "󰝟" : "󰕾"
                                color: root.controlsModel.volumeMuted ? Theme.menuMutedText : Theme.textStrong
                                font.pixelSize: Theme.barIconFontSize
                                // Speaker glyphs overflow their advance ~4px
                                // right; keep the ink clear of the percentage.
                                Layout.rightMargin: Theme.scaledSize(5)
                            }

                            UiText {
                                visible: root.controlsModel.volumeText !== "VOL unavailable"
                                text: root.controlsModel.volumePercent.toString() + "%"
                                color: root.controlsModel.volumeMuted ? Theme.menuMutedText : Theme.textStrong
                                font.pixelSize: Theme.panelFontSize
                            }
                        }

                        MouseArea {
                            id: controlsMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    root.controlsModel.volumeToggleMute();
                                } else {
                                    root.popupRequested(root, "controls");
                                    root.controlsModel.toggle();
                                }
                            }
                            onWheel: function(wheel) {
                                if (wheel.angleDelta.y > 0) {
                                    root.controlsModel.volumeUp();
                                } else if (wheel.angleDelta.y < 0) {
                                    root.controlsModel.volumeDown();
                                }
                                wheel.accepted = true;
                            }
                        }
                    }

                    PanelPill {
                        visible: root.panelSettingsModel.widgetEnabled("volume")
                            && root.controlsModel.micText !== "MIC unavailable"
                        Layout.preferredWidth: micRow.implicitWidth + Theme.compactWidgetHorizontalPadding * 2
                        Layout.preferredHeight: Theme.compactWidgetSize
                        hovered: micMouse.containsMouse

                        RowLayout {
                            id: micRow
                            anchors.centerIn: parent
                            spacing: Theme.compactSpacing

                            IconText {
                                text: root.controlsModel.micText === "MIC muted" ? "\uefc6" : "\ued03"
                                color: root.controlsModel.micText === "MIC muted" ? Theme.menuMutedText : Theme.textStrong
                                font.pixelSize: Theme.barIconFontSize
                                // The muted mic glyph overflows its advance by
                                // ~8px, hugging the pill's right edge and
                                // leaving the left padding looking empty; pull
                                // it left to balance the ink in the pill.
                                Layout.leftMargin: root.controlsModel.micText === "MIC muted"
                                    ? -Theme.scaledSize(4) : 0
                            }
                        }

                        MouseArea {
                            id: micMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    root.controlsModel.micToggleMute("panel");
                                } else {
                                    root.popupRequested(root, "controls");
                                    root.controlsModel.toggle();
                                }
                            }
                        }
                    }

                    PanelPill {
                        visible: root.controlsModel.brightnessAvailable
                        Layout.preferredWidth: brightnessRow.implicitWidth + Theme.compactWidgetHorizontalPadding * 2
                        Layout.preferredHeight: Theme.compactWidgetSize
                        hovered: brightnessMouse.containsMouse

                        RowLayout {
                            id: brightnessRow
                            anchors.centerIn: parent
                            spacing: Theme.compactSpacing

                            IconText {
                                text: "\udb81\udda8"
                                color: Theme.textStrong
                                font.pixelSize: Theme.barIconFontSize
                                // Sun glyph overflows its advance ~7px right;
                                // keep the ink clear of the percentage.
                                Layout.rightMargin: Theme.scaledSize(7)
                            }

                            UiText {
                                text: root.controlsModel.brightnessPercent + "%"
                                color: Theme.textStrong
                                font.pixelSize: Theme.panelFontSize
                            }
                        }

                        MouseArea {
                            id: brightnessMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: (mouse) =>
                                root.controlsModel.adjustBrightness(mouse.button === Qt.LeftButton)
                            onWheel: function(wheel) {
                                if (wheel.angleDelta.y > 0) root.controlsModel.adjustBrightness(true);
                                else if (wheel.angleDelta.y < 0) root.controlsModel.adjustBrightness(false);
                                wheel.accepted = true;
                            }
                        }
                    }

                    PanelPill {
                        id: batteryPill
                        visible: root.powerModel.batteryAvailable
                        Layout.preferredWidth: batteryRow.implicitWidth + Theme.compactWidgetHorizontalPadding * 2
                        Layout.preferredHeight: Theme.compactWidgetSize
                        hovered: batteryMouse.containsMouse

                        RowLayout {
                            id: batteryRow
                            anchors.centerIn: parent
                            spacing: Theme.compactSpacing

                            IconText {
                                text: root.batteryIcon(root.powerModel.batteryPercent, root.powerModel.batteryStatus)
                                color: root.batteryColor(root.powerModel.batteryPercent, root.powerModel.batteryStatus)
                                font.pixelSize: Theme.barIconFontSize
                            }

                            UiText {
                                text: root.powerModel.batteryPercent.toString() + "%"
                                color: root.batteryColor(root.powerModel.batteryPercent, root.powerModel.batteryStatus)
                                font.pixelSize: Theme.panelFontSize
                            }
                        }

                        MouseArea {
                            id: batteryMouse
                            anchors.fill: parent
                            hoverEnabled: true
                        }
                    }

                    PanelPill {
                        visible: root.panelSettingsModel.widgetEnabled("power")
                        Layout.preferredWidth: Theme.pillHeight
                        Layout.preferredHeight: Theme.pillHeight
                        active: root.powerMenuModel.visible
                        hovered: powerMouse.containsMouse

                        IconText {
                            anchors.centerIn: parent
                            text: "󰐥"
                            color: Theme.textStrong
                            font.pixelSize: Theme.barIconFontSize
                        }

                        MouseArea {
                            id: powerMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.popupRequested(root, "power");
                                root.powerMenuModel.toggle("panel");
                            }
                        }
                    }
                }
            }
        }
    }

    PanelTooltip {
        visible: logoButton.hovered
        anchorWindow: root
        anchorItem: logoButton
        label: "Control Center"
        anchorY: Theme.panelHeight
    }

    PanelTooltip {
        visible: sysPillBar.hovered
        anchorWindow: root
        anchorItem: sysPillBar
        label: root.sysPillModel.tooltipText
        anchorY: Theme.panelHeight
        rightAligned: true
    }

    PanelTooltip {
        visible: root.powerModel.batteryAvailable && batteryMouse.containsMouse
        anchorWindow: root
        anchorItem: batteryPill
        label: root.powerModel.batteryPercent.toString() + "% - " + root.powerModel.batteryStatus
        anchorY: Theme.panelHeight
        rightAligned: true
    }

    PanelTooltip {
        visible: bluetoothMouse.containsMouse
        anchorWindow: root
        anchorItem: bluetoothMouse
        label: root.bluetoothModel.statusText
        anchorY: Theme.panelHeight
        rightAligned: true
    }

    PanelTooltip {
        visible: networkMouse.containsMouse
        anchorWindow: root
        anchorItem: networkMouse
        label: root.networkModel.statusSsid.length > 0 ? root.networkModel.statusSsid : root.networkModel.statusText
        anchorY: Theme.panelHeight
        rightAligned: true
    }

    PanelTooltip {
        visible: controlsMouse.containsMouse
        anchorWindow: root
        anchorItem: controlsMouse
        label: root.controlsModel.volumeDisplayText
        anchorY: Theme.panelHeight
    }

    PanelTooltip {
        visible: micMouse.containsMouse
        anchorWindow: root
        anchorItem: micMouse
        label: root.controlsModel.micText
        anchorY: Theme.panelHeight
        rightAligned: true
    }

    PanelTooltip {
        visible: brightnessMouse.containsMouse
        anchorWindow: root
        anchorItem: brightnessMouse
        label: root.controlsModel.brightnessError.length > 0
            ? root.controlsModel.brightnessError
            : "Brightness " + root.controlsModel.brightnessPercent + "% · scroll/click to adjust"
        anchorY: Theme.panelHeight
        rightAligned: true
    }

    PanelTooltip {
        visible: powerMouse.containsMouse
        anchorWindow: root
        anchorItem: powerMouse
        label: "Power"
        anchorY: Theme.panelHeight
        rightAligned: true
    }

    PanelTooltip {
        visible: weatherMouse.containsMouse
        anchorWindow: root
        anchorItem: weatherMouse
        label: root.weatherModel.available
            ? (root.weatherModel.city + ": " + root.weatherModel.temp + "°C, " + root.weatherModel.desc)
            : "Weather (Click to view / refresh)"
        anchorY: Theme.panelHeight
    }

    PanelTooltip {
        visible: activeTitleMouse.containsMouse && activeTitlePill.displayTitle.trim().length > 0
        anchorWindow: root
        anchorItem: activeTitlePill
        label: activeTitlePill.displayTitle
        anchorY: Theme.panelHeight
    }
}
