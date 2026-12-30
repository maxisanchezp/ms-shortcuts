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
    title: qsTr("Shortcuts")
    color: theme.background
    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property color surface: Qt.tint(theme.background, Qt.alpha(theme.foreground, 0.055))
    readonly property color line: Qt.alpha(theme.foreground, 0.13)
    readonly property color muted: Qt.alpha(theme.foreground, 0.72)
    readonly property string query: search.text.trim().toLowerCase()
    readonly property var results: backend.rows.filter(row =>
        (row.action + " " + row.keys).toLowerCase().includes(query) ||
        row.keys.toLowerCase().replace(/ +/g, "").includes(query.replace(/ +/g, "")))

    component ActionButton: Button {
        id: button
        implicitHeight: 40
        topInset: 0
        bottomInset: 0
        leftPadding: 17
        rightPadding: 17
        contentItem: Label {
            text: button.text
            color: button.highlighted ? theme.accentForeground : theme.foreground
            font.pixelSize: 14
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
        }
        background: Rectangle {
            radius: theme.radius
            color: button.highlighted ? theme.accent : win.surface
            opacity: !button.enabled ? 0.4 : button.down ? 0.75 : button.hovered ? 0.9 : 1
            border.color: button.activeFocus ? theme.foreground : "transparent"
        }
    }
    component Field: TextField {
        id: field
        Layout.fillWidth: true
        implicitHeight: 44
        font.pixelSize: 15
        leftPadding: 14
        rightPadding: 14
        color: theme.foreground
        placeholderTextColor: win.muted
        background: Rectangle {
            radius: theme.radius
            color: win.surface
            border.color: field.activeFocus ? theme.accent : win.line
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
                width: Math.max(29, caption.implicitWidth + 18)
                height: 28
                radius: Math.min(4, theme.radius)
                color: win.surface
                border.color: win.line
                Label {
                    id: caption
                    anchors.centerIn: parent
                    text: parent.modelData
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
            }
        }
    }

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
        spacing: 18
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true
        RowLayout {
            spacing: 12
            Label {
                text: win.title
                font.pixelSize: 29
                font.weight: Font.DemiBold
            }
            Label {
                text: win.query ? win.results.length + " / " + backend.rows.length : backend.rows.length
                color: win.muted
                font.pixelSize: 16
                Layout.fillWidth: true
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
            placeholderText: qsTr("Search by action or key")
            onTextChanged: list.positionViewAtBeginning()
            Keys.onEscapePressed: clear()
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: win.results
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Rectangle {
                id: row
                required property var modelData
                width: list.width - 12
                height: 54
                color: hover.hovered ? win.surface : "transparent"
                HoverHandler { id: hover }
                RowLayout {
                    anchors.fill: parent
                    anchors.rightMargin: 8
                    anchors.leftMargin: 6
                    spacing: 14
                    Label {
                        Layout.fillWidth: true
                        text: row.modelData.action
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.pixelSize: 15
                    }
                    Keycaps { keys: row.modelData.keys }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.line }
                ToolTip.visible: hover.hovered
                ToolTip.delay: 900
                ToolTip.text: row.modelData.action
            }
            Label {
                anchors.centerIn: parent
                visible: !list.count
                text: backend.busy ? qsTr("Loading…") : backend.error || qsTr("No results")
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
        height: Math.min(win.height - 40, appMode ? 510 : 350)
        padding: 24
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
        Connections { target: backend; function onSaved() { editor.close(); search.clear() } }
        background: Rectangle { color: theme.background; radius: theme.radius; border.color: win.line }
        contentItem: ColumnLayout {
            spacing: 14
            enabled: !backend.busy
            Label { text: qsTr("New shortcut"); font.pixelSize: 23; font.weight: Font.DemiBold }
            Rectangle {
                id: capture
                Layout.fillWidth: true
                Layout.preferredHeight: 56
                color: win.surface
                radius: theme.radius
                border.color: activeFocus ? theme.accent : win.line
                activeFocusOnTab: true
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
                    text: qsTr("Command")
                    Layout.fillWidth: true
                    highlighted: !editor.appMode
                    onClicked: { editor.appMode = false; command.forceActiveFocus() }
                }
                ActionButton {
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
                    height: 38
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
            Label { text: "Ctrl + R    " + qsTr("Refresh") }
            Label { text: "Ctrl + Q    " + qsTr("Quit") }
            Label { text: "Esc          " + qsTr("Cancel") }
        }
    }
}
