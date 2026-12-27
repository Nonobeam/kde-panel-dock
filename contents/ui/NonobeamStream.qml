import QtQuick
import org.kde.taskmanager as Tasks
import org.kde.pipewire as PW

Item {
    id: stream
    required property string windowUuid
    // KPipeWire 6.0 reports the stream size on the first frame. 6.1 adds ready.
    readonly property bool ready: capture.nodeId > 0 &&
        ("ready" in video ? video.ready : video.streamSize.width > 0 && video.streamSize.height > 0)

    Tasks.ScreencastingRequest {
        id: capture
        uuid: stream.windowUuid
    }
    // Leave the consumer visible while waiting for frames. The card covers
    // it with the fallback until this particular stream is ready.
    PW.PipeWireSourceItem {
        id: video
        nodeId: capture.nodeId
        anchors.centerIn: parent
        readonly property real aspect: video.streamSize.height > 0
            ? video.streamSize.width / video.streamSize.height : 0
        width: aspect > 0 ? Math.min(parent.width, parent.height * aspect) : parent.width
        height: aspect > 0 ? Math.min(parent.height, parent.width / aspect) : parent.height
    }
}
