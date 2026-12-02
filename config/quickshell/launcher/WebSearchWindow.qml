import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.core

pragma ComponentBehavior: Bound

FloatingWindow {
    id: root

    required property var webSearchModel

    title: "dwm web search"
    visible: webSearchModel.visible
    screen: webSearchModel.targetScreen
    implicitWidth: 820
    implicitHeight: 600
    color: Theme.transparent

    function focusSearch() {
        searchInput.forceActiveFocus();
        searchInput.cursorPosition = searchInput.text.length;
    }

    onVisibleChanged: {
        if (visible) {
            Qt.callLater(root.focusSearch);
        }
    }

    ShellSurface {
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            spacing: Theme.popupSpacing

            LargeSurfaceHeader {
                Layout.fillWidth: true
                eyebrow: "Private web search"
                title: "SearXNG"
                subtitle: "Type to get suggestions / Tab to fill / Enter to search / Esc to close"
                status: root.webSearchModel.status
                statusColor: Theme.accent
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.largeSurfaceSearchHeight
                color: searchInput.activeFocus ? Theme.controlFocusFill : Theme.controlNormalFill
                border.color: searchInput.activeFocus ? Theme.controlFocusBorder : Theme.controlNormalBorder
                border.width: searchInput.activeFocus ? Theme.controlFocusBorderWidth : Theme.controlBorderWidth
                radius: Theme.largeSurfaceCardRadius

                IconText {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰖟"
                    color: searchInput.activeFocus ? Theme.menuActionText : Theme.menuMutedText
                }

                TextInput {
                    id: searchInput

                    anchors.fill: parent
                    anchors.leftMargin: 40
                    anchors.rightMargin: 14
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.controlFocusText
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.accentText
                    text: root.webSearchModel.query
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.inputFontSize
                    clip: true

                    onTextChanged: root.webSearchModel.setQuery(text)

                    Keys.onPressed: function(event) {
                        const ctrl = event.modifiers & Qt.ControlModifier;

                        if (event.key === Qt.Key_Down || (event.key === Qt.Key_N && ctrl)) {
                            root.webSearchModel.selectRelative(1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Up || (event.key === Qt.Key_P && ctrl)) {
                            root.webSearchModel.selectRelative(-1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Tab) {
                            searchInput.text = root.webSearchModel.acceptSuggestion();
                            searchInput.cursorPosition = searchInput.text.length;
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            root.webSearchModel.submitSelected();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Escape || (event.key === Qt.Key_C && ctrl)) {
                            root.webSearchModel.close();
                            event.accepted = true;
                        }
                    }
                }

                UiText {
                    anchors.left: parent.left
                    anchors.leftMargin: 40
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Search with SearXNG..."
                    color: Theme.menuMutedText
                    visible: searchInput.text.length === 0
                }
            }

            ListView {
                id: suggestionList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: root.webSearchModel.items
                currentIndex: root.webSearchModel.selectedIndex

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index

                    readonly property bool selected: index === root.webSearchModel.selectedIndex

                    width: suggestionList.width
                    height: 38
                    radius: Theme.largeSurfaceCardRadius
                    color: selected
                        ? Theme.menuActiveBackground
                        : (rowMouse.containsMouse ? Theme.controlHoverFill : Theme.transparent)
                    border.color: selected ? Theme.accent : Theme.transparent
                    border.width: selected ? 1 : 0

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        IconText {
                            text: row.modelData.isSuggestion ? "󰍉" : "󰖟"
                            color: row.selected ? Theme.accent : Theme.menuMutedText
                        }

                        UiText {
                            Layout.fillWidth: true
                            text: row.modelData.text
                            color: row.selected ? Theme.textStrong : Theme.text
                            elide: Text.ElideRight
                        }

                        UiText {
                            text: row.modelData.isSuggestion ? "suggestion" : "search"
                            color: Theme.menuMutedText
                            font.pixelSize: Theme.smallFontSize
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.webSearchModel.selectedIndex = row.index
                        onClicked: {
                            root.webSearchModel.selectedIndex = row.index;
                            root.webSearchModel.submitSelected();
                        }
                    }
                }
            }
        }
    }
}
