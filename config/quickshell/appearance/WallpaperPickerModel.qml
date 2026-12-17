import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

pragma ComponentBehavior: Bound

Scope {
    id: root

    property bool visible: false
    property var targetScreen: null
    property var images: []
    property string currentPath: ""
    property int selectedIndex: 0
    property string filterText: ""
    property string selectedSize: ""

    readonly property var filteredIndices: {
        const result = [];
        const needle = root.filterText.trim().toLowerCase();

        for (let i = 0; i < root.images.length; i++) {
            const image = root.images[i];
            if (needle.length === 0
                    || image.searchText.indexOf(needle) >= 0) {
                result.push(i);
            }
        }

        return result;
    }

    readonly property int selectedFilteredPosition: {
        const position = root.filteredIndices.indexOf(root.selectedIndex);
        return position >= 0 ? position : (root.filteredIndices.length > 0 ? 0 : -1);
    }

    readonly property var selectedImageData: (root.selectedIndex >= 0 && root.selectedIndex < root.images.length)
        ? root.images[root.selectedIndex] : null

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string selectionFile: root.runtimeDir + "/dwm-wallpaper-picker.selection"
    readonly property string doneFile: root.runtimeDir + "/dwm-wallpaper-picker.done"

    function status() {
        return root.visible ? "open" : "closed";
    }

    function formatLabel(rawName) {
        const cleaned = rawName.replace(/[-_]+/g, " ").replace(/\s+/g, " ").trim();
        if (cleaned.length === 0) {
            return rawName;
        }
        return cleaned.replace(/\b[a-z]/g, function(ch) { return ch.toUpperCase(); });
    }

    function open(rowsPath) {
        root.filterText = "";
        root.selectedSize = "";
        const path = (rowsPath && rowsPath.length > 0)
            ? rowsPath
            : (root.runtimeDir + "/dwm-wallpaper-picker.rows");
        rowsLoader.command = ["cat", "--", path];
        rowsLoader.running = true;
    }

    function openOnScreen(screen, rowsPath) {
        root.targetScreen = screen;
        root.open(rowsPath);
    }

    function close() {
        if (!root.visible) {
            return;
        }

        root.visible = false;
        doneToucher.command = ["touch", root.doneFile];
        doneToucher.running = true;
    }

    function parseRows(text) {
        const images = [];
        let current = "";
        const lines = text.split("\n");

        for (let i = 0; i < lines.length; i++) {
            const fields = lines[i].split("\t");

            if (fields.length < 2 || fields[0].length === 0) {
                continue;
            }

            if (fields[0] === "C") {
                current = fields[1] || "";
            } else if (fields[0] === "W" && fields.length >= 4) {
                const rawName = fields[2] || "";
                const label = root.formatLabel(rawName);
                images.push({
                    "path": fields[1],
                    "rawName": rawName,
                    "label": label,
                    "searchText": (label + " " + rawName + " " + fields[1]).toLowerCase(),
                    "thumb": fields[3],
                    "size": ""
                });
            }
        }

        if (images.length === 0) {
            root.visible = false;
            return;
        }

        root.currentPath = current;
        root.images = images;

        let index = 0;

        if (current.length > 0) {
            for (let j = 0; j < images.length; j++) {
                if (images[j].path === current) {
                    index = j;
                    break;
                }
            }
        }

        root.selectedIndex = index;
        root.selectedSize = images[index].size || "";
        root.visible = true;
    }

    function selectRelative(delta) {
        const indices = root.filteredIndices;

        if (indices.length === 0) {
            return;
        }

        let position = indices.indexOf(root.selectedIndex);
        if (position < 0) {
            position = 0;
        }

        position = (position + delta + indices.length) % indices.length;
        root.selectedIndex = indices[position];
    }

    function selectFilteredAbsolute(position) {
        const indices = root.filteredIndices;

        if (indices.length === 0) {
            return;
        }

        position = Math.max(0, Math.min(position, indices.length - 1));
        root.selectedIndex = indices[position];
    }

    function appendFilter(text) {
        if (text.length === 0) {
            return;
        }

        root.filterText = root.filterText + text;
    }

    function backspaceFilter() {
        if (root.filterText.length > 0) {
            root.filterText = root.filterText.slice(0, -1);
        }
    }

    function clearFilter() {
        root.filterText = "";
    }

    function applySelected() {
        const image = root.selectedImageData;

        if (!image) {
            root.close();
            return;
        }

        selectionWriter.command = [
            "sh", "-c",
            'printf "%s" "$1" > "$2" && touch "$3"',
            "dwm-wallpaper-picker-signal",
            image.path,
            root.selectionFile,
            root.doneFile
        ];
        selectionWriter.running = true;
        root.visible = false;
    }

    function fetchResolution() {
        const image = root.selectedImageData;

        if (!image || image.path.length === 0) {
            root.selectedSize = "";
            return;
        }

        if (image.size && image.size.length > 0) {
            root.selectedSize = image.size;
            return;
        }

        resolutionProbe.targetIndex = root.selectedIndex;
        resolutionProbe.command = [
            "sh", "-c",
            'vipsheader "$1" 2>/dev/null | head -n 1 | sed -n "s/.*[^0-9]\\([0-9][0-9]*x[0-9][0-9]*\\)[^0-9].*/\\1/p"',
            "dwm-wallpaper-resolution",
            image.path
        ];
        resolutionProbe.running = true;
    }

    function storeResolution(index, size) {
        if (index < 0 || index >= root.images.length) {
            return;
        }

        const images = root.images.slice();
        images[index] = Object.assign({}, images[index], { "size": size });
        root.images = images;
        if (index === root.selectedIndex) {
            root.selectedSize = size;
        }
    }

    onFilterTextChanged: {
        const indices = root.filteredIndices;

        if (indices.length > 0 && indices.indexOf(root.selectedIndex) < 0) {
            root.selectedIndex = indices[0];
        }
    }

    onSelectedIndexChanged: {
        const image = root.selectedImageData;
        root.selectedSize = (image && image.size) ? image.size : "";
        resolutionTimer.restart();
    }

    onVisibleChanged: {
        if (visible) {
            resolutionTimer.restart();
        } else {
            resolutionTimer.stop();
        }
    }

    Timer {
        id: resolutionTimer

        interval: 120
        repeat: false
        onTriggered: root.fetchResolution()
    }

    Process {
        id: rowsLoader

        command: []
        running: false

        stdout: StdioCollector {
            onStreamFinished: root.parseRows(this.text)
        }
    }

    Process {
        id: resolutionProbe

        property int targetIndex: -1

        command: []
        running: false

        stdout: StdioCollector {
            onStreamFinished: root.storeResolution(resolutionProbe.targetIndex, this.text.trim())
        }
    }

    Process {
        id: selectionWriter

        command: []
        running: false
    }

    Process {
        id: doneToucher

        command: []
        running: false
    }
}
