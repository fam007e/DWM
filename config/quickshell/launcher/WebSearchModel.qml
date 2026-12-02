import QtQuick
import Quickshell

Scope {
    id: root

    property bool visible: false
    property string query: ""
    property string status: "SearXNG (localhost:8888)"
    property int selectedIndex: 0
    property var targetScreen: null
    property var items: []
    property int requestSeq: 0
    readonly property string baseUrl: "http://localhost:8888"

    Timer {
        id: debounceTimer
        interval: 120
        repeat: false
        onTriggered: root.fetchSuggestions()
    }

    function open(screen) {
        if (screen !== undefined && screen !== null) {
            root.targetScreen = screen;
        }
        root.query = "";
        root.items = [];
        root.selectedIndex = 0;
        root.status = "SearXNG (localhost:8888)";
        root.visible = true;
    }

    function close() {
        debounceTimer.stop();
        root.requestSeq += 1;
        root.visible = false;
        root.query = "";
        root.items = [];
        root.selectedIndex = 0;
    }

    function toggle(screen) {
        if (root.visible) {
            root.close();
        } else {
            root.open(screen);
        }
    }

    function setQuery(text) {
        if (root.query === text) {
            return;
        }
        root.query = text;
        root.selectedIndex = 0;

        const trimmed = text.trim();
        if (trimmed.length === 0) {
            debounceTimer.stop();
            root.requestSeq += 1;
            root.items = [];
            root.status = "SearXNG (localhost:8888)";
            return;
        }

        root.items = [{ text: trimmed, isSuggestion: false }];
        root.status = "Fetching suggestions...";
        debounceTimer.restart();
    }

    function fetchSuggestions() {
        const trimmed = root.query.trim();
        if (!root.visible || trimmed.length === 0) {
            return;
        }

        const seq = ++root.requestSeq;
        const xhr = new XMLHttpRequest();
        const url = root.baseUrl + "/autocompleter?q=" + encodeURIComponent(trimmed);

        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return;
            }
            if (seq !== root.requestSeq || !root.visible) {
                return;
            }

            const nextItems = [{ text: trimmed, isSuggestion: false }];
            if (xhr.status === 200) {
                try {
                    const parsed = JSON.parse(xhr.responseText);
                    const list = Array.isArray(parsed) && Array.isArray(parsed[1]) ? parsed[1] : [];
                    const seen = {};
                    seen[trimmed.toLowerCase()] = true;

                    for (let i = 0; i < list.length && nextItems.length < 10; i++) {
                        const s = String(list[i]).trim();
                        if (s.length > 0 && !seen[s.toLowerCase()]) {
                            seen[s.toLowerCase()] = true;
                            nextItems.push({ text: s, isSuggestion: true });
                        }
                    }
                    root.status = list.length > 0
                        ? (nextItems.length - 1) + " suggestions"
                        : "No suggestions";
                } catch (err) {
                    root.status = "SearXNG (localhost:8888)";
                }
            } else {
                root.status = "SearXNG offline — Enter to open";
            }

            root.items = nextItems;
            if (root.selectedIndex >= nextItems.length) {
                root.selectedIndex = 0;
            }
        };

        xhr.open("GET", url);
        xhr.send();
    }

    function selectRelative(delta) {
        if (root.items.length === 0) {
            root.selectedIndex = 0;
            return;
        }
        const next = root.selectedIndex + delta;
        if (next < 0) {
            root.selectedIndex = 0;
        } else if (next >= root.items.length) {
            root.selectedIndex = root.items.length - 1;
        } else {
            root.selectedIndex = next;
        }
    }

    function acceptSuggestion() {
        if (root.selectedIndex < 0 || root.selectedIndex >= root.items.length) {
            return root.query;
        }
        const chosen = root.items[root.selectedIndex].text;
        root.setQuery(chosen);
        return chosen;
    }

    function submitSelected() {
        let target = root.query.trim();
        if (root.selectedIndex >= 0 && root.selectedIndex < root.items.length) {
            target = root.items[root.selectedIndex].text;
        }
        if (target.length === 0) {
            return;
        }
        const searchUrl = root.baseUrl + "/search?q=" + encodeURIComponent(target);
        Quickshell.execDetached(["xdg-open", searchUrl]);
        root.close();
    }
}
