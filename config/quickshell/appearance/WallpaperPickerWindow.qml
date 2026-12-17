import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import qs.core

pragma ComponentBehavior: Bound

// Angled-card wallpaper carousel, ported from priard/omarchy-all-backgrounds
// (MIT) and Omarchy's ImagePicker.qml / ImagePickerModel.js: a full-workarea
// transparent overlay with a selected 768x475 card anchored on the left,
// overlapping 108x432 skewed slices cascading right, hover scrubbing with
// hysteresis, mouse wheel stepping, and live filename filtering.
FloatingWindow {
    id: root

    required property var wallpaperPickerModel

    // ── Omarchy picker geometry ──────────────────────────────────────────────
    readonly property int expandedWidth: 768
    readonly property int expandedHeight: 475
    readonly property int sliceWidth: 108
    readonly property int sliceHeight: 432
    readonly property int sliceSpacing: -30
    readonly property int skewOffset: 28
    readonly property int itemStep: sliceWidth + sliceSpacing
    readonly property int sliceCount: 13
    readonly property real pillShear: -skewOffset / expandedHeight

    readonly property color pillColor: root.withAlpha(Theme.popupBackground, 0.90)
    readonly property color pillTextColor: {
        const pill = Qt.color(Theme.popupBackground);
        if (root.contrast(Theme.text, pill) >= 4.5) {
            return Theme.text;
        }
        return root.contrast("#000000", pill) >= root.contrast("#ffffff", pill) ? "#000000" : "#ffffff";
    }

    readonly property int totalCount: wallpaperPickerModel.images.length
    readonly property int filteredCount: wallpaperPickerModel.filteredIndices.length

    title: "dwm wallpaper picker"
    visible: wallpaperPickerModel.visible
    screen: wallpaperPickerModel.targetScreen
    implicitWidth: root.screen ? root.screen.width : 1920
    implicitHeight: (root.screen ? root.screen.height : 1080) - Theme.panelHeight
    color: Theme.transparent

    function withAlpha(colorString, alpha) {
        const color = Qt.color(colorString);
        return Qt.rgba(color.r, color.g, color.b, alpha);
    }

    function luminance(color) {
        const adjust = (channel) => channel <= 0.03928
            ? channel / 12.92
            : Math.pow((channel + 0.055) / 1.055, 2.4);
        return 0.2126 * adjust(color.r) + 0.7152 * adjust(color.g) + 0.0722 * adjust(color.b);
    }

    function contrast(first, second) {
        const firstLuminance = root.luminance(Qt.color(first));
        const secondLuminance = root.luminance(Qt.color(second));
        const lighter = Math.max(firstLuminance, secondLuminance);
        const darker = Math.min(firstLuminance, secondLuminance);
        return (lighter + 0.05) / (darker + 0.05);
    }

    function fileUrl(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    onVisibleChanged: {
        if (visible) {
            Qt.callLater(function() {
                carousel.syncWindow();
                carousel.forceActiveFocus();
            });
        }
    }

    // Transparent click-to-cancel backdrop covering the entire work area.
    MouseArea {
        anchors.fill: parent
        z: 0
        onClicked: root.wallpaperPickerModel.close()
    }

    Item {
        id: stage

        anchors.centerIn: parent
        width: Math.min(parent.width - 64, root.expandedWidth + root.sliceCount * root.itemStep)
        height: root.expandedHeight + 130
        z: 1

        // Block clicks inside the carousel bounding box from reaching the
        // cancel backdrop.
        MouseArea {
            anchors.fill: parent
            z: 0
            onClicked: function(mouse) { mouse.accepted = true; }
        }

        // Top pill centered over the selected card (matches screenshot layout).
        Item {
            id: viewHeader

            x: carousel.x + root.expandedWidth / 2 - width / 2
            y: carousel.y - height - 16
            width: viewTitlePill.width
            height: viewTitlePill.height

            Rectangle {
                id: viewTitlePill

                width: viewTitleText.contentWidth + 28
                height: viewTitleText.contentHeight + 10
                radius: height / 2
                color: root.pillColor
                antialiasing: true

                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(
                        1, root.pillShear, 0, -root.pillShear * viewTitlePill.height / 2,
                        0, 1, 0, 0,
                        0, 0, 1, 0,
                        0, 0, 0, 1
                    )
                }

                Text {
                    id: viewTitleText

                    anchors.centerIn: parent
                    text: {
                        const countLabel = root.filteredCount === root.totalCount
                            ? "All Wallpapers · " + root.totalCount
                            : "Wallpapers · " + root.filteredCount + " / " + root.totalCount;
                        return "↑  " + countLabel + "  ↓";
                    }
                    color: root.pillTextColor
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontBodySize
                    font.bold: true
                }
            }
        }

        Item {
            id: carousel

            x: 0
            y: 52
            width: stage.width
            height: root.expandedHeight
            clip: true
            focus: true

            readonly property int previewRadius: Math.max(
                root.sliceCount + 1,
                Math.min(18, Math.ceil(carousel.width / root.itemStep) + 1)
            )
            property var scrubAnchor: null

            ListModel {
                id: visibleImages
            }

            Repeater {
                model: visibleImages

                delegate: SliceCard {}
            }

            function syncWindow() {
                const indices = root.wallpaperPickerModel.filteredIndices;
                const position = root.wallpaperPickerModel.selectedFilteredPosition;
                const desired = [];

                if (position >= 0 && indices.length > 0) {
                    const end = Math.min(indices.length - 1, position + carousel.previewRadius);
                    for (let i = position; i <= end; i++) {
                        desired.push({
                            "imageIndex": indices[i],
                            "relativeIndex": i - position
                        });
                    }
                }

                const keep = {};
                for (let d = 0; d < desired.length; d++) {
                    keep[desired[d].imageIndex] = true;
                }

                for (let r = visibleImages.count - 1; r >= 0; r--) {
                    if (!keep[visibleImages.get(r).imageIndex]) {
                        visibleImages.remove(r);
                    }
                }

                for (let d = 0; d < desired.length; d++) {
                    const entry = desired[d];
                    let existing = -1;
                    let insertAt = visibleImages.count;

                    for (let r = 0; r < visibleImages.count; r++) {
                        if (visibleImages.get(r).imageIndex === entry.imageIndex) {
                            existing = r;
                        }
                    }

                    if (existing >= 0) {
                        if (visibleImages.get(existing).relativeIndex !== entry.relativeIndex) {
                            visibleImages.setProperty(existing, "relativeIndex", entry.relativeIndex);
                        }
                    } else {
                        for (let r = 0; r < visibleImages.count; r++) {
                            const currentIdx = visibleImages.get(r).imageIndex;
                            for (let e = d + 1; e < desired.length; e++) {
                                if (desired[e].imageIndex === currentIdx) {
                                    insertAt = r;
                                    r = visibleImages.count;
                                    break;
                                }
                            }
                        }
                        visibleImages.insert(insertAt, entry);
                    }
                }
            }

            // Anchor-based horizontal scrub with 6px hysteresis to prevent
            // boundary jitter (ported from Omarchy ImagePickerModel.js, MIT).
            function scrubPositionAt(x) {
                const indices = root.wallpaperPickerModel.filteredIndices;
                if (indices.length === 0 || carousel.scrubAnchor === null) {
                    return -1;
                }

                const dx = x - carousel.scrubAnchor.anchorX;
                const half = root.itemStep / 2;
                const hysteresis = 6;
                const absDx = Math.abs(dx);

                if (absDx < half + hysteresis) {
                    return carousel.scrubAnchor.anchorPos;
                }

                const steps = Math.floor((absDx - hysteresis) / root.itemStep) + 1;
                const delta = dx >= 0 ? steps : -steps;
                return Math.max(0, Math.min(indices.length - 1, carousel.scrubAnchor.anchorPos + delta));
            }

            function scrubTo(x) {
                const target = carousel.scrubPositionAt(x);
                if (target >= 0 && target !== root.wallpaperPickerModel.selectedFilteredPosition) {
                    root.wallpaperPickerModel.selectFilteredAbsolute(target);
                }
            }

            Connections {
                target: root.wallpaperPickerModel

                function onImagesChanged() { carousel.syncWindow(); }
                function onSelectedIndexChanged() { carousel.syncWindow(); }
                function onFilterTextChanged() { carousel.syncWindow(); }
            }

            MouseArea {
                id: scrubArea

                anchors.fill: parent
                z: 300
                hoverEnabled: true

                onEntered: {
                    carousel.scrubAnchor = {
                        "anchorX": scrubArea.mouseX,
                        "anchorPos": root.wallpaperPickerModel.selectedFilteredPosition
                    };
                }

                onPositionChanged: {
                    if (carousel.scrubAnchor === null) {
                        carousel.scrubAnchor = {
                            "anchorX": scrubArea.mouseX,
                            "anchorPos": root.wallpaperPickerModel.selectedFilteredPosition
                        };
                    } else {
                        carousel.scrubTo(scrubArea.mouseX);
                    }
                }

                onExited: carousel.scrubAnchor = null

                onClicked: function(mouse) {
                    const position = carousel.scrubPositionAt(mouse.x);
                    if (position < 0) {
                        return;
                    }

                    if (position === root.wallpaperPickerModel.selectedFilteredPosition) {
                        root.wallpaperPickerModel.applySelected();
                    } else {
                        root.wallpaperPickerModel.selectFilteredAbsolute(position);
                    }
                }

                onWheel: function(wheel) {
                    const delta = wheel.angleDelta.y !== 0
                        ? -Math.sign(wheel.angleDelta.y)
                        : Math.sign(wheel.angleDelta.x);
                    if (delta !== 0) {
                        root.wallpaperPickerModel.selectRelative(delta);
                        wheel.accepted = true;
                    }
                }
            }

            Keys.onPressed: function(event) {
                const ctrl = event.modifiers & Qt.ControlModifier;

                if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab || (event.key === Qt.Key_P && ctrl)) {
                    root.wallpaperPickerModel.selectRelative(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab || (event.key === Qt.Key_N && ctrl)) {
                    root.wallpaperPickerModel.selectRelative(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_PageDown) {
                    root.wallpaperPickerModel.selectRelative(10);
                    event.accepted = true;
                } else if (event.key === Qt.Key_PageUp) {
                    root.wallpaperPickerModel.selectRelative(-10);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Home) {
                    root.wallpaperPickerModel.selectFilteredAbsolute(0);
                    event.accepted = true;
                } else if (event.key === Qt.Key_End) {
                    root.wallpaperPickerModel.selectFilteredAbsolute(root.wallpaperPickerModel.filteredIndices.length - 1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.wallpaperPickerModel.applySelected();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape || (event.key === Qt.Key_C && ctrl)) {
                    if (root.wallpaperPickerModel.filterText.length > 0) {
                        root.wallpaperPickerModel.clearFilter();
                    } else {
                        root.wallpaperPickerModel.close();
                    }
                    event.accepted = true;
                } else if (event.key === Qt.Key_Backspace) {
                    root.wallpaperPickerModel.backspaceFilter();
                    event.accepted = true;
                } else if (event.text.length === 1 && event.text >= " "
                        && (event.modifiers & ~(Qt.KeypadModifier | Qt.AltModifier | Qt.ShiftModifier)) === 0) {
                    root.wallpaperPickerModel.appendFilter(event.text);
                    event.accepted = true;
                }
            }
        }

        // Bottom pills centered under the selected card (label + optional filter).
        Column {
            x: carousel.x + root.expandedWidth / 2 - width / 2
            y: carousel.y + carousel.height + 16
            spacing: 8

            Rectangle {
                id: selectedLabelPill

                anchors.horizontalCenter: parent.horizontalCenter
                visible: selectedLabelText.text.length > 0
                width: selectedLabelText.contentWidth + 28
                height: selectedLabelText.contentHeight + 10
                radius: height / 2
                color: root.pillColor
                antialiasing: true

                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(
                        1, root.pillShear, 0, -root.pillShear * selectedLabelPill.height / 2,
                        0, 1, 0, 0,
                        0, 0, 1, 0,
                        0, 0, 0, 1
                    )
                }

                Text {
                    id: selectedLabelText

                    anchors.centerIn: parent
                    text: root.filteredCount === 0
                        ? "No matches"
                        : (root.wallpaperPickerModel.selectedImageData
                            ? root.wallpaperPickerModel.selectedImageData.label
                            : "")
                    color: root.pillTextColor
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontBodySize
                    font.bold: true
                }
            }

            Rectangle {
                id: filterPill

                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.wallpaperPickerModel.filterText.length > 0
                width: filterText.contentWidth + 24
                height: filterText.contentHeight + 8
                radius: height / 2
                color: root.pillColor
                antialiasing: true

                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(
                        1, root.pillShear, 0, -root.pillShear * filterPill.height / 2,
                        0, 1, 0, 0,
                        0, 0, 1, 0,
                        0, 0, 0, 1
                    )
                }

                Text {
                    id: filterText

                    anchors.centerIn: parent
                    text: "Filter: " + root.wallpaperPickerModel.filterText
                    color: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontBodySmallSize
                    font.bold: true
                }
            }
        }
    }

    component SliceCard: Item {
        id: sliceCard

        required property int imageIndex
        required property int relativeIndex

        readonly property bool isSelected: relativeIndex === 0
        readonly property var itemData: root.wallpaperPickerModel.images[imageIndex] || null
        property bool usingFallback: false

        x: isSelected
            ? 0
            : root.expandedWidth + root.sliceSpacing + (relativeIndex - 1) * root.itemStep
        y: isSelected ? 0 : Math.round((root.expandedHeight - root.sliceHeight) / 2)
        width: isSelected ? root.expandedWidth : root.sliceWidth
        height: isSelected ? root.expandedHeight : root.sliceHeight
        z: isSelected ? 100 : 50 - Math.min(Math.abs(relativeIndex), 40)
        visible: relativeIndex >= 0

        readonly property real borderWidth: isSelected ? 3 : 1
        readonly property real edgeInset: borderWidth / 2

        Behavior on x {
            enabled: !Theme.reducedMotion
            NumberAnimation {
                duration: Theme.animationFast
                easing.type: Easing.OutCubic
            }
        }

        Shape {
            id: maskShape

            anchors.fill: parent
            visible: false
            preferredRendererType: Shape.CurveRenderer
            layer.enabled: true
            layer.samples: 4
            layer.smooth: true
            antialiasing: true

            ShapePath {
                fillColor: "#ffffff"
                strokeColor: "transparent"
                strokeWidth: -1
                startX: root.skewOffset + sliceCard.edgeInset
                startY: sliceCard.edgeInset

                PathLine { x: maskShape.width - sliceCard.edgeInset; y: sliceCard.edgeInset }
                PathLine { x: maskShape.width - root.skewOffset - sliceCard.edgeInset; y: maskShape.height - sliceCard.edgeInset }
                PathLine { x: sliceCard.edgeInset; y: maskShape.height - sliceCard.edgeInset }
                PathLine { x: root.skewOffset + sliceCard.edgeInset; y: sliceCard.edgeInset }
            }
        }

        Item {
            anchors.fill: parent

            layer.enabled: true
            layer.smooth: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: maskShape
                maskThresholdMin: 0.5
                maskSpreadAtMin: 0.08
            }

            Image {
                id: sliceImage

                anchors.fill: parent
                asynchronous: true
                cache: false
                smooth: true
                mipmap: true
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(root.expandedWidth, root.expandedHeight)
                source: {
                    if (!sliceCard.itemData) {
                        return "";
                    }
                    if (sliceCard.usingFallback && sliceCard.itemData.path.length > 0) {
                        return root.fileUrl(sliceCard.itemData.path);
                    }
                    return root.fileUrl(sliceCard.itemData.thumb);
                }

                onStatusChanged: {
                    if (status === Image.Error && !sliceCard.usingFallback
                            && sliceCard.itemData && sliceCard.itemData.path.length > 0) {
                        sliceCard.usingFallback = true;
                    }
                }
            }
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: "transparent"
                strokeColor: sliceCard.isSelected
                    ? Theme.textStrong
                    : root.withAlpha(Theme.borderStrong, 0.45)
                strokeWidth: sliceCard.borderWidth
                joinStyle: ShapePath.MiterJoin
                miterLimit: 4
                startX: root.skewOffset + sliceCard.edgeInset
                startY: sliceCard.edgeInset

                PathLine { x: sliceCard.width - sliceCard.edgeInset; y: sliceCard.edgeInset }
                PathLine { x: sliceCard.width - root.skewOffset - sliceCard.edgeInset; y: sliceCard.height - sliceCard.edgeInset }
                PathLine { x: sliceCard.edgeInset; y: sliceCard.height - sliceCard.edgeInset }
                PathLine { x: root.skewOffset + sliceCard.edgeInset; y: sliceCard.edgeInset }
            }
        }

        Text {
            id: resolutionText

            visible: sliceCard.isSelected && root.wallpaperPickerModel.selectedSize.length > 0
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 22
            anchors.bottomMargin: 16
            text: root.wallpaperPickerModel.selectedSize.replace("x", " × ")
            color: root.pillTextColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontCaptionSize
            font.bold: true

            Rectangle {
                z: -1
                anchors.centerIn: parent
                width: parent.contentWidth + 18
                height: parent.contentHeight + 6
                radius: height / 2
                color: root.pillColor
                visible: parent.visible && parent.text !== ""
                antialiasing: true

                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(
                        1, root.pillShear, 0, -root.pillShear * height / 2,
                        0, 1, 0, 0,
                        0, 0, 1, 0,
                        0, 0, 0, 1
                    )
                }
            }
        }
    }
}
