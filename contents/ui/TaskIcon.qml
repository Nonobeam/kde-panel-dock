pragma ComponentBehavior: Bound

import QtQuick
import QtQml.Models as DockModels
import org.kde.plasma.core as DockCore
import QtQuick.Window
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: taskIcon

    property var    taskModel:     null
    property int    taskIndex:     0
    property int    baseSize:      48
    property real   maxScale:      1.4
    property int    hoverLift:     0
    property int    hoveredIndex:  -1
    property string launcherUrl:   ""

    property var    decoration:    null
    property bool   isLauncher:    false
    property bool   isWindow:      false
    property bool   isActive:      false
    property bool   isMinimized:   false
    property bool   isGroupParent: false
    property string appName:       ""

    property bool canLaunch: true
    property bool canMinimize: true
    property bool canMaximize: true
    property bool canClose: true
    property bool isMaximized: false
    readonly property bool singleWindow: isWindow && !isGroupParent && !isLauncher
    property bool pinned: false
    property int childCount: 0

    signal pinRequested(string url)

    function modelIndex() {
        return taskModel.makeModelIndex(taskIndex)
    }

    function windowIndex(i) {
        return isGroupParent
            ? taskModel.makeModelIndex(taskIndex, i)
            : modelIndex()
    }

    function closeWindows() {
        if (!canClose) return
        if (singleWindow) {
            taskModel.requestClose(modelIndex())
            return
        }
        if (!isGroupParent || members.count !== childCount || taskModel.rowCount(modelIndex()) !== childCount) return

        // Closing a child may synchronously shrink the group or leave one single window.
        const epoch = dockHost.interactionEpoch
        const targets = []
        for (let i = 0; i < members.count; ++i) {
            const member = members.itemAt(i)
            targets.push(member && member.closable ? member.windowId : "")
        }
        for (let i = targets.length - 1; i >= 0; --i) {
            if (!taskReady() || dockHost.interactionEpoch !== epoch) break
            if (!targets[i]) continue
            if (isGroupParent && taskModel.rowCount(modelIndex()) !== members.count) break
            if (windowIdAt(i) !== targets[i]) break
            if (!(isGroupParent ? members.itemAt(i)?.closable : canClose)) continue
            const index = windowIndex(i)
            if (index.valid) taskModel.requestClose(index)
        }
    }

    function windowIdAt(row) {
        if (isGroupParent) return members.itemAt(row)?.windowId ?? ""
        return row === 0 && singleWindow && taskIds?.length ? String(taskIds[0]) : ""
    }

    signal hoverEntered()
    signal hoverExited()
    signal removeRequested(string url)
    signal reorderStarted()
    signal reorderMoved(real mouseLocalX)
    signal reorderEnded()

    implicitWidth:  baseSize
    implicitHeight: baseSize

    // ── Magnification ─────────────────────────────────────────────────────────
    readonly property real magnification: hoveredIndex >= 0 && taskIndex === hoveredIndex ? 1.0 : 0.0

    readonly property real iconTarget: baseSize * (1.0 + (maxScale - 1.0) * magnification)
    property real iconDrawSize: baseSize
    onIconTargetChanged: iconDrawSize = iconTarget
    Behavior on iconDrawSize { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    // ── Drag state: 0=idle, 1=horiz(reorder), 2=vert(remove) ─────────────────
    property int  dragMode:  0
    property real pressedX:  0
    property real pressedY:  0

    Behavior on opacity { NumberAnimation { duration: 120 } }

    // ── App icon ──────────────────────────────────────────────────────────────
    Kirigami.Icon {
        id: drawnIcon
        anchors {
            bottom:           parent.bottom
            bottomMargin:     3 + Math.round(taskIcon.hoverLift * taskIcon.magnification)
            horizontalCenter: parent.horizontalCenter
        }
        Behavior on anchors.bottomMargin { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        width:  taskIcon.iconDrawSize
        height: taskIcon.iconDrawSize
        source: taskIcon.decoration
        smooth: true; antialiasing: true
        opacity: taskIcon.isMinimized ? 0.55 : 1.0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }

    // Trash icon during remove-drag
    Kirigami.Icon {
        anchors.centerIn: parent
        width:  taskIcon.baseSize * 0.5
        height: taskIcon.baseSize * 0.5
        source: "user-trash-symbolic"
        visible: taskIcon.dragMode === 2
    }

    // ── Running dot ───────────────────────────────────────────────────────────
    Rectangle {
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 1 }
        width: 4; height: 4; radius: 2
        visible: taskIcon.isGroupParent || (taskIcon.isWindow && !taskIcon.isLauncher)
        color:   taskIcon.isActive ? "#ffffff" : "#60626e"
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    QQC2.ToolTip.visible: mouseArea.containsMouse && !taskIcon.isGroupParent && !taskIcon.isWindow && !flyout.active && taskIcon.dragMode === 0 && taskIcon.appName !== ""
    QQC2.ToolTip.text:    taskIcon.appName
    QQC2.ToolTip.delay:   700

    property var dockHost: null
    property int dockEdge
    property var taskIds
    property string taskTitle
    readonly property var panelWindow: taskIcon.Window.window
    readonly property bool dockShown: visible && opacity > 0 && !!panelWindow && panelWindow.visible && panelWindow.opacity > 0
    readonly property int totalWindows: isGroupParent ? members.count : (singleWindow ? 1 : 0)
    property int page: 0
    property int memberRevision: 0
    // Observe child roles through QML. No roleNames() or cached QModelIndex.
    Item {
        visible: false
        Repeater {
            id: members
            onItemAdded: ++taskIcon.memberRevision
            onItemRemoved: ++taskIcon.memberRevision
            model: DockModels.DelegateModel {
                model: taskIcon.isGroupParent && taskIcon.taskIndex >= 0 ? taskIcon.taskModel : null
                rootIndex: model
                           ? taskIcon.modelIndex() : taskIcon.taskModel ? taskIcon.taskModel.index(-1, -1) : undefined
                delegate: Item {
                    required property var model
                    readonly property var ids: model.WinIdList
                    readonly property string windowId: ids?.length ? String(ids[0]) : ""
                    readonly property string titleText: String(model.display || i18n("Window"))
                    readonly property bool selected: !!model.IsActive
                    readonly property bool closable: model.IsClosable ?? true
                }
            }
        }
    }

    property string pressedKey: ""
    property string popupKey: ""
    property double lastCycleTime: 0
    property int lastCycleRow: -1
    readonly property string taskKey: JSON.stringify([
        dockHost ? dockHost.interactionEpoch : -1, taskIndex, String(launcherUrl),
        isGroupParent, isLauncher, isWindow, childCount, memberRevision, windowIds(taskIds)
    ])

    function windowIds(ids) {
        const keys = []
        if (ids) for (let i = 0; i < ids.length; ++i) keys.push(String(ids[i]))
        return keys
    }
    function taskReady() {
        return !!taskModel && !!dockHost && dockShown && taskIndex >= 0 &&
               taskIndex < taskModel.rowCount() && modelIndex().valid
    }
    function dismissOwner() {
        const owner = dockHost && dockHost.popupOwner
        if (owner) owner.dismissDock()
    }
    onTaskKeyChanged: {
        dismissDock()
        if (pressedKey) cancelGesture()
        lastCycleRow = -1
    }
    function cycleWindow() {
        dismissDock()
        if (!taskReady()) return
        const base = modelIndex()
        const count = taskModel.rowCount(base)
        let active = -1
        const focused = taskModel.activeTask
        if (focused && focused.valid && focused.parent.valid &&
            focused.parent.row === taskIndex && focused.row < count)
            active = focused.row
        if (active < 0 && members.count === count) {
            for (let i = 0; i < count; ++i) {
                const child = members.itemAt(i)
                if (child && child.selected) { active = i; break }
            }
        }
        const now = Date.now()
        // KWin may acknowledge the previous request after a second click.
        if (lastCycleRow >= 0 && lastCycleRow < count &&
            now >= lastCycleTime && now - lastCycleTime < 300)
            active = lastCycleRow
        if (count > 0) {
            const next = (active + 1) % count
            const idx = taskModel.makeModelIndex(taskIndex, next)
            if (idx.valid) {
                lastCycleTime = now
                lastCycleRow = next
                taskModel.requestActivate(idx)
                return
            }
        }
        taskModel.requestActivate(base)
    }

    function dismissDock() {
        popupKey = ""
        openDelay.stop()
        leaveDelay.stop()
        if (flyout.item) flyout.item.visible = false
        flyout.active = false
        if (dockHost && dockHost.popupOwner === taskIcon)
            dockHost.popupOwner = null
    }

    function openDock(menu) {
        openDelay.stop()
        if (!taskReady() || dockHost.dragActive || (!menu && !totalWindows)) return
        dismissOwner()
        dockHost.popupOwner = taskIcon
        page = 0
        flyout.menu = menu
        popupKey = taskKey
        flyout.active = true
        checkPointer()
    }

    function checkPointer() {
        if (!flyout.active) return
        if (mouseArea.containsMouse || flyout.inside) leaveDelay.stop()
        else leaveDelay.restart()
    }

    Connections {
        target: taskIcon.panelWindow
        function onScreenChanged() { taskIcon.cancelGesture(); taskIcon.dismissDock() }
    }
    onDockShownChanged: if (!dockShown) { cancelGesture(); dismissDock() }
    onTotalWindowsChanged: {
        page = 0
        if (popupKey) dismissDock()
    }

    Timer {
        id: openDelay
        interval: 350
        onTriggered: if (mouseArea.containsMouse && !mouseArea.pressed && taskIcon.dockHost && !taskIcon.dockHost.dragActive)
                         taskIcon.openDock(false)
    }
    Timer {
        id: leaveDelay
        interval: 260
        onTriggered: if (!mouseArea.containsMouse && !flyout.inside) taskIcon.dismissDock()
    }
    Loader {
        id: flyout
        active: false
        property bool menu: false
        property bool inside: false
        onInsideChanged: taskIcon.checkPointer()
        onActiveChanged: if (!active) inside = false
        onStatusChanged: if (status === Loader.Error) taskIcon.dismissDock()
        sourceComponent: DockCore.Dialog {
            id: dialog
            visualParent: taskIcon
            location: taskIcon.dockEdge
            flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint |
                   (flyout.menu ? Qt.Tool : Qt.ToolTip | Qt.WindowDoesNotAcceptFocus)
            hideOnWindowDeactivate: flyout.menu
            Component.onCompleted: {
                visible = true
                if (flyout.menu) requestActivate()
            }
            onVisibleChanged: if (!visible && taskIcon.popupKey && flyout.active && flyout.item === dialog)
                                  taskIcon.dismissDock()

            mainItem: Item {
                id: body
                readonly property int available: Math.max(180, taskIcon.Screen.width - 80)
                readonly property int cardWidth: Math.min(244, available)
                readonly property int capacity: Math.max(1, Math.min(4, Math.floor((available + 8) / (cardWidth + 8))))
                readonly property int startAt: taskIcon.page * capacity
                readonly property int shown: Math.max(0, Math.min(capacity, taskIcon.totalWindows - startAt))
                onCapacityChanged: taskIcon.page = 0
                width: flyout.menu ? Math.min(available, 290) : Math.max(1, shown * (cardWidth + 8) - 8)
                height: flyout.menu ? actions.implicitHeight : 184 + (paging.visible ? 42 : 0)
                focus: true
                Keys.onEscapePressed: taskIcon.dismissDock()
                HoverHandler {
                    onHoveredChanged: flyout.inside = hovered
                }

                Column {
                    id: actions
                    visible: flyout.menu
                    width: parent.width
                    spacing: 3
                    Repeater {
                        model: [
                            [i18n("New window"), "window-new", taskIcon.isLauncher || taskIcon.canLaunch],
                            [taskIcon.pinned ? i18n("Unpin from dock") : i18n("Pin to dock"),
                             taskIcon.pinned ? "window-unpin" : "window-pin", !!taskIcon.launcherUrl],
                            [taskIcon.isMinimized ? i18n("Unminimize") : i18n("Minimize"), "window-minimize", taskIcon.singleWindow && taskIcon.canMinimize],
                            [taskIcon.isMaximized ? i18n("Unmaximize") : i18n("Maximize"),
                             taskIcon.isMaximized ? "window-restore" : "window-maximize", taskIcon.singleWindow && taskIcon.canMaximize],
                            [i18n("Show windows"), "view-grid", taskIcon.isGroupParent],
                            [taskIcon.isGroupParent ? i18n("Close windows on this desktop") : i18n("Close window"), "window-close", taskIcon.totalWindows > 0 && taskIcon.canClose]
                        ]
                        delegate: QQC2.ItemDelegate {
                            required property int index
                            required property var modelData
                            width: actions.width
                            height: Math.max(44, implicitHeight)
                            visible: modelData[2]
                            text: modelData[0]
                            icon.name: modelData[1]
                            font.pixelSize: 16
                            hoverEnabled: true
                            onClicked: taskIcon.runAction(index)
                        }
                    }
                }
                Row {
                    spacing: 8
                    Repeater {
                        model: flyout.menu ? 0 : body.shown
                        delegate: DockWindowPreview {
                            required property int index
                            readonly property int rowNumber: body.startAt + index
                            readonly property var member: {
                                const revision = taskIcon.memberRevision
                                return taskIcon.isGroupParent && rowNumber < members.count
                                    ? members.itemAt(rowNumber) : null
                            }
                            width: body.cardWidth
                            height: 184
                            ids: member ? member.ids : (taskIcon.isGroupParent ? [] : taskIcon.taskIds)
                            titleText: member ? member.titleText : taskIcon.taskTitle
                            selected: member ? member.selected : taskIcon.isActive
                            closable: member ? member.closable : taskIcon.canClose
                            captureAllowed: flyout.active && dialog.visible && taskIcon.dockShown &&
                                            taskIcon.popupKey === taskIcon.taskKey
                            fallbackIcon: taskIcon.decoration
                            onChosen: function(closeIt, token) { taskIcon.chooseWindow(rowNumber, closeIt, token) }
                        }
                    }
                }
                Row {
                    id: paging
                    visible: !flyout.menu && taskIcon.totalWindows > body.capacity
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    spacing: 10
                    QQC2.ToolButton {
                        text: "‹"
                        Accessible.name: i18n("Previous page")
                        enabled: taskIcon.page > 0
                        onClicked: --taskIcon.page
                    }
                    QQC2.Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (taskIcon.page + 1) + " / " + Math.ceil(taskIcon.totalWindows / body.capacity)
                    }
                    QQC2.ToolButton {
                        text: "›"
                        Accessible.name: i18n("Next page")
                        enabled: body.startAt + body.shown < taskIcon.totalWindows
                        onClicked: ++taskIcon.page
                    }
                }
            }
        }
    }

    function chooseWindow(row, closeIt, expectedId) {
        if (!taskReady() || popupKey !== taskKey || row < 0 || row >= totalWindows) {
            dismissDock()
            return
        }
        const base = modelIndex()
        if (isGroupParent && taskModel.rowCount(base) !== members.count) {
            dismissDock()
            return
        }
        const identity = taskKey
        dismissDock()
        if (identity !== taskKey || !taskReady()) return
        if (!expectedId || windowIdAt(row) !== expectedId) return
        if (closeIt && !(isGroupParent ? members.itemAt(row)?.closable : canClose)) return
        const idx = windowIndex(row)
        if (!idx.valid) return
        if (closeIt) taskModel.requestClose(idx)
        else taskModel.requestActivate(idx)
    }

    function runAction(action) {
        const identity = popupKey
        dismissDock()
        if (!taskReady() || identity !== taskKey) return
        switch (action) {
        case 0: taskModel.requestNewInstance(modelIndex()); break
        case 1:
            if (pinned) removeRequested(launcherUrl)
            else pinRequested(launcherUrl)
            break
        case 2: taskModel.requestToggleMinimized(modelIndex()); break
        case 3: taskModel.requestToggleMaximized(modelIndex()); break
        case 4: openDock(false); break
        case 5: closeWindows(); break
        }
    }

    property int gestureButton: Qt.NoButton
    property bool suppressClick: false

    function cancelGesture() {
        if (dragMode === 1 && dockHost) dockHost.stopReorder()
        dragMode = 0
        gestureButton = Qt.NoButton
        pressedKey = ""
        suppressClick = true
    }

    Component.onDestruction: {
        if (dragMode === 1 && dockHost) dockHost.stopReorder()
        if (dockHost && dockHost.popupOwner === taskIcon) dockHost.popupOwner = null
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        anchors.topMargin: Math.min(0, Math.floor(drawnIcon.y))
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onEntered: {
            taskIcon.hoverEntered()
            if (!flyout.active && taskIcon.totalWindows && !pressed &&
                taskIcon.dockHost && !taskIcon.dockHost.dragActive)
                openDelay.restart()
            taskIcon.checkPointer()
        }
        onExited: {
            taskIcon.hoverExited()
            openDelay.stop()
            taskIcon.checkPointer()
        }
        onCanceled: {
            taskIcon.cancelGesture()
            taskIcon.dismissDock()
        }
        onPressed: function(mouse) {
            if (taskIcon.gestureButton !== Qt.NoButton || !taskIcon.taskReady()) {
                taskIcon.cancelGesture()
                return
            }
            openDelay.stop()
            taskIcon.dismissOwner()
            taskIcon.gestureButton = mouse.button
            taskIcon.pressedKey = taskIcon.taskKey
            taskIcon.suppressClick = false
            const point = mapToGlobal(mouse.x, mouse.y)
            taskIcon.pressedX = point.x
            taskIcon.pressedY = point.y
        }

        onPositionChanged: function(mouse) {
            if (taskIcon.gestureButton !== Qt.LeftButton || !(pressedButtons & Qt.LeftButton)) return
            const point = mapToGlobal(mouse.x, mouse.y)
            const dx = Math.abs(point.x - taskIcon.pressedX)
            const dy = taskIcon.pressedY - point.y
            const limit = Math.max(8, Qt.styleHints.startDragDistance)
            if (!taskIcon.dragMode) {
                if (dx >= limit && dx > Math.abs(dy) * 1.5) {
                    taskIcon.suppressClick = true
                    taskIcon.dragMode = 1
                    taskIcon.reorderStarted()
                } else if (dy > 40 && taskIcon.pinned && taskIcon.launcherUrl) {
                    taskIcon.suppressClick = true
                    taskIcon.dragMode = 2
                }
            }
            if (taskIcon.dragMode === 1) taskIcon.reorderMoved(mouse.x)
            else if (taskIcon.dragMode === 2 && dy < 30) taskIcon.dragMode = 0
        }

        onReleased: function(mouse) {
            if (mouse.button !== taskIcon.gestureButton || taskIcon.pressedKey !== taskIcon.taskKey ||
                !taskIcon.taskReady()) {
                taskIcon.cancelGesture()
                return
            }
            const mode = taskIcon.dragMode
            taskIcon.gestureButton = Qt.NoButton
            taskIcon.dragMode = 0
            taskIcon.pressedKey = ""
            if (mode === 1) {
                taskIcon.reorderEnded()
                return
            }
            if (mode === 2) {
                if (taskIcon.pinned && taskIcon.pressedY - mapToGlobal(mouse.x, mouse.y).y >= 30)
                    taskIcon.removeRequested(taskIcon.launcherUrl)
                return
            }
            if (taskIcon.suppressClick || !contains(Qt.point(mouse.x, mouse.y))) return
            if (mouse.button === Qt.RightButton) {
                taskIcon.openDock(true)
                return
            }
            const idx = taskIcon.modelIndex()
            if (taskIcon.isGroupParent) taskIcon.cycleWindow()
            else if (taskIcon.isLauncher) taskIcon.taskModel.requestNewInstance(idx)
            else if (taskIcon.isActive && taskIcon.isWindow && !taskIcon.isMinimized)
                taskIcon.taskModel.requestToggleMinimized(idx)
            else taskIcon.taskModel.requestActivate(idx)
        }
    }
}
