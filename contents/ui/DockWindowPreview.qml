import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: card
    required property var ids
    required property string titleText
    required property bool selected
    required property var fallbackIcon
    property bool closable: true
    property bool captureAllowed: true
    signal chosen(bool closeIt, string token)
    readonly property string uuid: ids && ids.length ? String(ids[0]) : ""
    readonly property bool canStream: uuid.startsWith("{") === uuid.endsWith("}") && /^\{?[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\}?$/i.test(uuid)

    Rectangle {
        anchors.fill: parent
        radius: 9
        color: hover.hovered ? Kirigami.Theme.alternateBackgroundColor : Kirigami.Theme.backgroundColor
        border.color: card.selected || hover.hovered ? Kirigami.Theme.highlightColor : "transparent"
        border.width: 2
    }
    HoverHandler { id: hover }
    QQC2.Label {
        anchors { left: parent.left; right: closeButton.left; top: parent.top; margins: 10 }
        text: card.titleText || i18n("Window")
        textFormat: Text.PlainText
        elide: Text.ElideMiddle
    }
    Item {
        anchors { fill: parent; margins: 8; topMargin: 40 }
        clip: true
        Loader {
            id: stream
            anchors.fill: parent
            active: false
        }
        Rectangle {
            anchors.fill: parent
            color: Kirigami.Theme.backgroundColor
            visible: !stream.item || stream.item.windowUuid !== card.uuid || !stream.item.ready
            Kirigami.Icon {
                anchors.centerIn: parent
                width: 52
                height: 52
                source: card.fallbackIcon
            }
        }
    }

    // Each loader instance owns one immutable capture request. Never render
    // the previous page's frames under another window's title.
    readonly property string captureKey: captureAllowed && enabled && visible && canStream ? uuid : ""
    function resetStream() {
        startStream.stop()
        stream.active = false
        if (captureKey) startStream.restart()
    }
    onCaptureKeyChanged: resetStream()
    Component.onCompleted: resetStream()
    Timer {
        id: startStream
        interval: 45
        onTriggered: {
            if (!card.captureKey) return
            stream.setSource(Qt.resolvedUrl("NonobeamStream.qml"), {windowUuid: card.captureKey})
            stream.active = true
        }
    }
    MouseArea {
        anchors.fill: parent
        property string pressedUuid: ""
        onCanceled: pressedUuid = ""
        onPressed: pressedUuid = card.uuid
        onClicked: card.chosen(false, pressedUuid)
    }
    QQC2.ToolButton {
        id: closeButton
        visible: card.closable && !!card.uuid
        anchors { top: parent.top; right: parent.right; margins: 2 }
        width: 36
        height: 36
        icon.name: "window-close"
        Accessible.name: i18n("Close %1", card.titleText)
        property string pressedUuid: ""
        onCanceled: pressedUuid = ""
        onPressed: pressedUuid = card.uuid
        onClicked: card.chosen(true, pressedUuid)
    }
}
