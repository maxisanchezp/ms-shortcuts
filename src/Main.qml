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
    font.family: Qt.fontFamilies().includes("Adwaita Sans") ? "Adwaita Sans" : "sans-serif"
    readonly property bool hasSymbols: Qt.fontFamilies().includes("Material Symbols Rounded")
    readonly property string mono: Qt.fontFamilies().includes("JetBrainsMono Nerd Font")
        ? "JetBrainsMono Nerd Font" : "monospace"
    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property color panel: Qt.tint(theme.background, Qt.alpha(theme.foreground, 0.045))
    readonly property color surface: Qt.tint(theme.background, Qt.alpha(theme.foreground, 0.055))
    readonly property color line: Qt.alpha(theme.foreground, 0.12)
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
            Behavior on opacity { NumberAnimation { duration: 110 } }
            border.color: button.activeFocus ? theme.foreground :
                          button.tab && button.highlighted ? Qt.alpha(theme.accent, 0.5) : "transparent"
        }
    }
    component Field: TextField {
        id: field
        // Shown while the field is empty, instead of placeholderText, which
        // Material floats onto the border.
        property string hint
        Accessible.name: hint
        Layout.fillWidth: true
        implicitHeight: 46
        font.pixelSize: 15
        leftPadding: 14
        rightPadding: 14
        color: theme.foreground
        selectionColor: theme.accent
        selectedTextColor: theme.accentForeground
        background: Rectangle {
            radius: theme.radius
            color: win.panel
            border.color: field.activeFocus ? theme.accent : win.line
        }
        Label {
            objectName: "hint"
            anchors.fill: parent
            anchors.leftMargin: field.leftPadding
            anchors.rightMargin: field.rightPadding
            visible: !field.text && !field.preeditText
            text: field.hint
            color: win.muted
            font: field.font
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }
    }
    component FilterTab: Button {
        id: filterTab
        topInset: 0
        bottomInset: 0
        leftInset: 0
        rightInset: 0
        leftPadding: 2
        rightPadding: 2
        topPadding: 0
        bottomPadding: 0
        implicitHeight: 42
        implicitWidth: contentItem.implicitWidth + leftPadding + rightPadding
        contentItem: Label {
            text: filterTab.text
            color: filterTab.highlighted ? theme.accent : filterTab.hovered ? theme.foreground : win.muted
            font.pixelSize: 14
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
        }
        background: Rectangle {
            color: "transparent"
            border.color: filterTab.visualFocus ? theme.accent : "transparent"
            radius: theme.radius
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 2
                color: theme.accent
                opacity: filterTab.highlighted ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 140 } }
            }
        }
    }
    component Keycaps: Row {
        id: caps
        property string keys
        spacing: 5
        Repeater {
            model: caps.keys.split(" + ")
            delegate: Rectangle {
                required property string modelData
                width: Math.max(29, caption.implicitWidth + 17)
                height: 29
                radius: Math.min(6, theme.radius)
                color: modelData === "Super" ? Qt.alpha(theme.accent, 0.12) : win.surface
                border.color: modelData === "Super" ? Qt.alpha(theme.accent, 0.28) : win.line
                Label {
                    id: caption
                    anchors.centerIn: parent
                    text: parent.modelData
                    color: parent.modelData === "Super" ? theme.accent : theme.foreground
                    font.family: win.mono
                    font.pixelSize: 12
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
        anchors.margins: 28
        anchors.bottomMargin: 12
        spacing: 12
        LayoutMirroring.enabled: Qt.locale().textDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true
        RowLayout {
            Layout.fillWidth: true
            spacing: 13
            Layout.bottomMargin: 8
            Image {
                source: "qrc:/ms-shortcuts.png"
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
                    font.pixelSize: 27
                    font.weight: Font.DemiBold
                    font.letterSpacing: -0.9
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
                Layout.preferredWidth: 94
                highlighted: true
                enabled: !backend.busy && backend.rows.length > 0
                onClicked: editor.start()
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Field {
                id: search
                objectName: "search"
                leftPadding: 43
                rightPadding: 76
                hint: qsTr("Search by action or key")
                Keys.onEscapePressed: clear()
                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: 13
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 22
                    text: win.hasSymbols ? "\ue8b6" : "⚲"
                    color: win.muted
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    visible: !search.text
                    text: "Ctrl + F"
                    font.family: win.mono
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
            Button {
                id: sortButton
                topInset: 0
                bottomInset: 0
                leftInset: 0
                rightInset: 0
                objectName: "sortButton"
                Layout.preferredWidth: 50
                Layout.preferredHeight: 46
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
                    color: win.nameOrder ? Qt.alpha(theme.accent, 0.13) : sortButton.hovered ? win.surface : win.panel
                    border.color: sortButton.visualFocus ? theme.foreground :
                        win.nameOrder ? Qt.alpha(theme.accent, 0.45) : win.line
                    Behavior on color { ColorAnimation { duration: 130 } }
                }
                contentItem: Item {
                    Row {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: win.nameOrder ? 0 : -2
                        spacing: -3
                        Label {
                            text: win.hasSymbols ? "\ue164" : "≡"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 24
                            color: sortButton.ink
                        }
                        Label {
                            visible: !!win.nameOrder
                            text: win.hasSymbols ? "\ue5db" : "↓"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 17
                            anchors.verticalCenter: parent.verticalCenter
                            color: sortButton.ink
                            rotation: win.nameOrder === 1 ? 180 : 0
                            Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: -12
            spacing: 26
            FilterTab {
                text: qsTr("All")
                highlighted: !win.customOnly
                onClicked: win.customOnly = false
            }
            FilterTab {
                objectName: "customTab"
                text: qsTr("Custom commands")
                highlighted: win.customOnly
                onClicked: win.customOnly = true
            }
            Item { Layout.fillWidth: true }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: win.line
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            objectName: "shortcuts"
            model: win.results
            spacing: 0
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
                width: list.width - 8
                height: Math.max(54, combinations.implicitHeight + 24)
                radius: Math.min(theme.radius, 8)
                color: hover.hovered || (ListView.isCurrentItem && list.activeFocus && list.keyboardNavigation)
                    ? Qt.alpha(theme.accent, 0.1) : "transparent"
                HoverHandler { id: hover }
                RowLayout {
                    anchors.fill: parent
                    anchors.rightMargin: 6
                    anchors.leftMargin: 4
                    spacing: 14
                    Label {
                        Layout.fillWidth: true
                        id: actionLabel
                        text: row.modelData.action
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.pixelSize: 15
                        font.weight: Font.Medium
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
                    width: parent.width
                    height: 1
                    color: Qt.alpha(theme.foreground, 0.085)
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
                    source: "qrc:/ms-shortcuts.png"
                    sourceSize: Qt.size(64, 64)
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    mipmap: true
                }
                Label { text: qsTr("New shortcut"); font.pixelSize: 22; font.weight: Font.DemiBold; font.letterSpacing: -0.6 }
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
                hint: qsTr("Enter a command")
                onAccepted: if (save.enabled) save.clicked()
            }
            Field {
                id: filter
                visible: editor.appMode
                hint: qsTr("Find an application")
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
