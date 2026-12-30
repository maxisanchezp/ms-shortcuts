import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 820
    height: 650
    minimumWidth: 580
    minimumHeight: 460
    visible: true
    title: "MS Shortcuts"
    color: theme.background
    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property color panel: Qt.tint(theme.background, Qt.alpha(theme.foreground, 0.035))
    readonly property color shadow: Qt.alpha("black", theme.light ? 0.12 : 0.28)
    readonly property color surface: Qt.tint(theme.background, Qt.alpha(theme.foreground, 0.055))
    readonly property color line: Qt.alpha(theme.foreground, 0.13)
    readonly property color muted: Qt.alpha(theme.foreground, 0.72)
    readonly property string query: search.text.trim().toLowerCase()
    property bool customOnly: false
    property int nameOrder: 0
    readonly property var actions: {
        const groups = new Map()
        const items = []
        for (const row of backend.rows) {
            let entry = groups.get(row.group)
            if (!entry) {
                entry = {action: row.action, keys: [], custom: false}
                items.push(entry)
                if (row.group) groups.set(row.group, entry)
            }
            if (!entry.keys.includes(row.keys)) entry.keys.push(row.keys)
            if (row.custom) entry.custom = true
        }
        return items
    }
    readonly property var shortcuts: customOnly ? actions.filter(row => row.custom) : actions
    readonly property int totalKeys: shortcuts.reduce((count, row) => count + row.keys.length, 0)
    readonly property int visibleKeys: results.reduce((count, row) => count + row.keys.length, 0)
    readonly property var results: {
        const compact = query.replace(/ +/g, "")
        const filtered = shortcuts.filter(row => row.action.toLowerCase().includes(query) ||
            row.keys.some(keys => keys.toLowerCase().includes(query) ||
                keys.toLowerCase().replace(/ +/g, "").includes(compact)))
        if (nameOrder)
            filtered.sort((a, b) => nameOrder * a.action.toLowerCase().localeCompare(b.action.toLowerCase()))
        return filtered
    }
    onResultsChanged: {
        list.keyboardNavigation = false
        list.positionViewAtBeginning()
    }

    component ActionButton: Button {
        id: button
        implicitHeight: 42
        property bool tab: false
        topInset: 0
        bottomInset: 0
        leftPadding: 17
        rightPadding: 17
        contentItem: Label {
            text: button.text
            color: button.highlighted && !button.tab ? theme.accentForeground :
                button.highlighted ? theme.accent : theme.foreground
            font.pixelSize: 14
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
        }
        background: Rectangle {
            radius: theme.radius
            color: button.tab ? (button.highlighted ? Qt.alpha(theme.accent, 0.15) : "transparent")
                              : button.highlighted ? theme.accent : win.surface
            opacity: !button.enabled ? 0.4 : button.down ? 0.75 : button.hovered ? 0.9 : 1
            border.color: button.activeFocus ? theme.foreground :
                          button.tab && button.highlighted ? Qt.alpha(theme.accent, 0.5) : "transparent"
        }
    }
    component Field: TextField {
        id: field
        Layout.fillWidth: true
        implicitHeight: 46
        font.pixelSize: 15
        leftPadding: 14
        rightPadding: 14
        color: theme.foreground
        placeholderTextColor: win.muted
        selectionColor: theme.accent
        selectedTextColor: theme.accentForeground
        background: Rectangle {
            radius: theme.radius
            color: win.panel
            border.color: field.activeFocus ? theme.accent : win.line
        }
    }
    component Keycaps: Row {
        id: caps
        property string keys
        spacing: 6
        Repeater {
            model: caps.keys.split(" + ")
            delegate: Rectangle {
                required property string modelData
                width: Math.max(31, caption.implicitWidth + 19)
                height: 31
                radius: Math.min(7, theme.radius)
                color: win.shadow
                Rectangle {
                    anchors.fill: parent
                    anchors.bottomMargin: 2
                    radius: parent.radius
                    border.color: win.line
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.tint(theme.background, Qt.alpha(theme.foreground, 0.105)) }
                        GradientStop { position: 1; color: win.surface }
                    }
                }
                Label {
                    id: caption
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -1
                    text: parent.modelData
                    color: parent.modelData === "Super" ? theme.accent : theme.foreground
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
            }
        }
    }

    Shortcut { sequence: "Ctrl+T"; enabled: !editor.visible; onActivated: win.customOnly = !win.customOnly }
    Shortcut { sequence: "Ctrl+R"; enabled: !editor.visible; onActivated: backend.refresh() }
    Shortcut { sequence: "Ctrl+N"; enabled: !editor.visible && !backend.busy && backend.rows.length > 0; onActivated: editor.start() }
    Shortcut { sequence: "Ctrl+F"; enabled: !editor.visible; onActivated: search.forceActiveFocus() }
    Shortcut { sequence: "Ctrl+Q"; enabled: !editor.visible; onActivated: win.close() }
    Shortcut { sequence: "F1"; enabled: !editor.visible; onActivated: help.open() }
    onClosing: event => {
        if (editor.visible && !backend.busy && !backend.preview) {
            event.accepted = false
            editor.close()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 26
        anchors.bottomMargin: 12
        spacing: 14
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true
        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            Image {
                source: "qrc:/atajos.png"
                sourceSize: Qt.size(88, 88)
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
                fillMode: Image.PreserveAspectFit
                mipmap: true
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Label {
                    Layout.fillWidth: true
                    text: win.title
                    font.pixelSize: 25
                    font.weight: Font.DemiBold
                    font.letterSpacing: -0.7
                }
                Label {
                    text: win.query ? qsTr("%1 of %2 shortcuts").arg(win.visibleKeys).arg(win.totalKeys)
                                    : qsTr("%1 shortcuts").arg(win.totalKeys)
                    color: win.muted
                    font.pixelSize: 13
                }
            }
            ActionButton {
                text: qsTr("+ Add")
                highlighted: true
                enabled: !backend.busy && backend.rows.length > 0
                onClicked: editor.start()
            }
        }
        Field {
            id: search
            objectName: "search"
            leftPadding: 43
            rightPadding: 72
            placeholderText: qsTr("Search by action or key")
            Keys.onEscapePressed: clear()
            Item {
                width: 18
                height: 18
                anchors.left: parent.left
                anchors.leftMargin: 15
                anchors.verticalCenter: parent.verticalCenter
                Rectangle {
                    width: 13
                    height: 13
                    radius: 7
                    border.width: 2
                    border.color: win.muted
                    color: "transparent"
                }
                Rectangle {
                    x: 10
                    y: 13
                    width: 8
                    height: 2
                    radius: 1
                    rotation: 45
                    color: win.muted
                }
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 14
                visible: !search.text
                text: "Ctrl + F"
                font.pixelSize: 12
                color: win.muted
            }
            ToolButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: !!search.text
                text: "×"
                font.pixelSize: 22
                onClicked: { search.clear(); search.forceActiveFocus() }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            ActionButton {
                tab: true
                text: qsTr("All")
                highlighted: !win.customOnly
                onClicked: win.customOnly = false
            }
            ActionButton {
                objectName: "customTab"
                tab: true
                text: qsTr("Custom commands")
                highlighted: win.customOnly
                onClicked: win.customOnly = true
            }
            Item { Layout.fillWidth: true }
            Button {
                id: sortButton
                objectName: "sortButton"
                Layout.preferredWidth: 46
                Layout.preferredHeight: 42
                padding: 0
                readonly property color ink: win.nameOrder ? theme.accent : theme.foreground
                readonly property string hint: win.nameOrder === 0 ? qsTr("Sort A–Z")
                    : win.nameOrder === 1 ? qsTr("Sort Z–A") : qsTr("Sort by key")
                Accessible.name: hint
                onClicked: win.nameOrder = win.nameOrder === 0 ? 1 : win.nameOrder === 1 ? -1 : 0
                ToolTip.visible: hovered || visualFocus
                ToolTip.delay: 400
                ToolTip.text: hint
                background: Rectangle {
                    radius: theme.radius
                    color: win.nameOrder ? Qt.alpha(theme.accent, 0.15) : win.surface
                    border.color: sortButton.visualFocus ? theme.foreground :
                        win.nameOrder ? Qt.alpha(theme.accent, 0.5) : win.line
                    opacity: sortButton.down ? 0.7 : sortButton.hovered ? 0.9 : 1
                }
                contentItem: Item {
                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !win.nameOrder
                            spacing: 3
                            Repeater {
                                model: [13, 9, 5]
                                delegate: Rectangle {
                                    required property int modelData
                                    width: modelData
                                    height: 2
                                    radius: 1
                                    color: sortButton.ink
                                }
                            }
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !!win.nameOrder
                            Label {
                                text: win.nameOrder === 1 ? "A" : "Z"
                                color: sortButton.ink
                                font.pixelSize: 11
                                font.bold: true
                            }
                            Label {
                                text: win.nameOrder === 1 ? "Z" : "A"
                                color: sortButton.ink
                                font.pixelSize: 11
                                font.bold: true
                            }
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "↓"
                            font.pixelSize: 21
                            color: sortButton.ink
                        }
                    }
                }
            }
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            objectName: "shortcuts"
            model: win.results
            spacing: 1
            focus: true
            keyNavigationEnabled: true
            property bool keyboardNavigation: false
            Keys.onPressed: keyboardNavigation = true
            highlightMoveDuration: 0
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Rectangle {
                id: row
                required property var modelData
                width: list.width - 12
                height: Math.max(55, combinations.implicitHeight + 22)
                radius: Math.min(theme.radius, 8)
                color: hover.hovered || (ListView.isCurrentItem && list.activeFocus && list.keyboardNavigation)
                    ? Qt.alpha(theme.accent, 0.1) : "transparent"
                HoverHandler { id: hover }
                RowLayout {
                    anchors.fill: parent
                    anchors.rightMargin: 10
                    anchors.leftMargin: 12
                    spacing: 14
                    Label {
                        Layout.fillWidth: true
                        id: actionLabel
                        text: row.modelData.action
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.pixelSize: 15
                    }
                    Column {
                        id: combinations
                        spacing: 6
                        Repeater {
                            model: row.modelData.keys
                            delegate: Keycaps {
                                required property string modelData
                                keys: modelData
                                x: combinations.width - width
                            }
                        }
                    }
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - 22
                    height: 1
                    color: Qt.alpha(theme.foreground, 0.075)
                }
                ToolTip.visible: hover.hovered && actionLabel.truncated
                ToolTip.delay: 900
                ToolTip.text: row.modelData.action
            }
            Label {
                anchors.centerIn: parent
                visible: !list.count
                text: backend.busy ? qsTr("Loading…") : backend.error ||
                    (win.customOnly && !win.query ? qsTr("No custom commands") : qsTr("No results"))
                color: win.muted
            }
        }
        Label {
            visible: backend.error !== "" && !editor.visible && list.count > 0
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: backend.error
        }
    }

    Popup {
        id: editor
        objectName: "editor"
        anchors.centerIn: Overlay.overlay
        width: Math.min(490, win.width - 40)
        height: Math.min(win.height - 40, appMode ? 528 : 364)
        padding: height < 470 && appMode ? 16 : 24
        modal: true
        Overlay.modal: Rectangle { color: "#77000000" }
        focus: true
        closePolicy: backend.busy ? Popup.NoAutoClose : Popup.CloseOnEscape
        property bool appMode: false
        Shortcut { sequence: "Ctrl+Tab"; enabled: editor.opened; onActivated: editor.appMode = !editor.appMode }
        property string selected: ""
        readonly property var matches: backend.apps.filter(app =>
            app.name.toLowerCase().includes(filter.text.trim().toLowerCase()))
        function start() {
            appMode = false
            selected = ""
            filter.clear()
            command.clear()
            backend.capture(0, 0, 0)
            open()
        }
        onOpened: capture.forceActiveFocus()
        onClosed: search.forceActiveFocus()
        Connections {
            target: backend
            function onSaved() {
                if (editor.appMode) win.customOnly = false
                editor.close()
                search.clear()
            }
        }
        background: Rectangle { color: theme.background; radius: theme.radius; border.color: win.line }
        contentItem: ColumnLayout {
            spacing: editor.height < 470 && editor.appMode ? 8 : 14
            enabled: !backend.busy
            RowLayout {
                spacing: 10
                Image {
                    source: "qrc:/atajos.png"
                    sourceSize: Qt.size(64, 64)
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    mipmap: true
                }
                Label { text: qsTr("New shortcut"); font.pixelSize: 22; font.weight: Font.DemiBold }
            }
            Rectangle {
                id: capture
                Layout.fillWidth: true
                Layout.preferredHeight: editor.height < 470 && editor.appMode ? 48 : 60
                color: activeFocus ? Qt.alpha(theme.accent, 0.08) : win.panel
                radius: theme.radius
                border.color: activeFocus ? theme.accent : win.line
                activeFocusOnTab: true
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: capture.forceActiveFocus() }
                Keys.onShortcutOverride: event => { event.accepted = event.key !== Qt.Key_Escape }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) return
                    event.accepted = true
                    if ([Qt.Key_Meta, Qt.Key_Alt, Qt.Key_Shift, Qt.Key_Control].includes(event.key)) return
                    backend.capture(event.key, event.modifiers, event.nativeScanCode)
                    if (backend.chord && !backend.conflict)
                        (editor.appMode ? filter : command).forceActiveFocus()
                }
                Label {
                    anchors.centerIn: parent
                    visible: !backend.chord
                    text: qsTr("Press a key combination")
                    color: win.muted
                    font.pixelSize: 15
                }
                Keycaps { anchors.centerIn: parent; visible: !!backend.chord; keys: backend.chord }
            }
            RowLayout {
                ActionButton {
                    tab: true
                    text: qsTr("Command")
                    Layout.fillWidth: true
                    highlighted: !editor.appMode
                    onClicked: { editor.appMode = false; command.forceActiveFocus() }
                }
                ActionButton {
                    tab: true
                    objectName: "application"
                    text: qsTr("Application")
                    Layout.fillWidth: true
                    highlighted: editor.appMode
                    onClicked: { editor.appMode = true; filter.forceActiveFocus() }
                }
            }
            Field {
                id: command
                objectName: "command"
                visible: !editor.appMode
                placeholderText: qsTr("Enter a command")
                onAccepted: if (save.enabled) save.clicked()
            }
            Field {
                id: filter
                visible: editor.appMode
                placeholderText: qsTr("Find an application")
                onTextChanged: { editor.selected = ""; choices.positionViewAtBeginning() }
                onAccepted: if (choices.count) editor.selected = editor.matches[0].id
            }
            ListView {
                id: choices
                visible: editor.appMode
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: editor.matches
                ScrollBar.vertical: ScrollBar {}
                delegate: ItemDelegate {
                    id: choice
                    required property var modelData
                    width: choices.width - 12
                    height: 40
                    background: Rectangle {
                        radius: Math.min(8, theme.radius)
                        color: choice.highlighted ? Qt.alpha(theme.accent, 0.14) :
                            choice.hovered ? win.surface : "transparent"
                    }
                    highlighted: editor.selected === modelData.id
                    onClicked: editor.selected = modelData.id
                    contentItem: Label {
                        text: choice.modelData.name
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                        color: choice.highlighted ? theme.accent : theme.foreground
                        font.pixelSize: 15
                    }
                }
                Label { anchors.centerIn: parent; visible: !choices.count; text: qsTr("No results") }
            }
            Label {
                Layout.fillWidth: true
                Layout.fillHeight: !editor.appMode
                Layout.maximumHeight: 48
                Layout.minimumHeight: 20
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                textFormat: Text.PlainText
                color: backend.error || backend.conflict ? theme.colors.color1 || theme.foreground : win.muted
                text: backend.error || (backend.conflict ? qsTr("Already assigned to %1").arg(backend.conflict)
                    : backend.chord ? qsTr("Click the keys to change them") : qsTr("Use Super, Ctrl, Alt or Shift"))
                font.pixelSize: 14
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                ActionButton { text: qsTr("Cancel"); onClicked: editor.close() }
                ActionButton {
                    id: save
                    text: qsTr("Save")
                    highlighted: true
                    enabled: !!backend.chord && !backend.conflict && (editor.appMode ? !!editor.selected : !!command.text.trim())
                    onClicked: backend.save(editor.appMode ? "" : command.text, editor.appMode ? editor.selected : "")
                }
            }
        }
    }
    Popup {
        id: help
        anchors.centerIn: Overlay.overlay
        modal: true
        Overlay.modal: Rectangle { color: "#77000000" }
        focus: true
        padding: 24
        background: Rectangle { color: theme.background; radius: theme.radius; border.color: win.line }
        contentItem: ColumnLayout {
            spacing: 12
            Label { text: "Ctrl + N    " + qsTr("New shortcut") }
            Label { text: "Ctrl + F    " + qsTr("Search by action or key") }
            Label { text: "Ctrl + T    " + qsTr("Custom commands") }
            Label { text: "Ctrl + R    " + qsTr("Refresh") }
            Label { text: "Ctrl + Q    " + qsTr("Quit") }
            Label { text: "Esc          " + qsTr("Cancel") }
        }
    }
}
