import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root
    property var popupOwner: null
    property int interactionEpoch: 0

    function stopReorder() {
        dragActive = false
        dragFromIndex = -1
        dragToIndex = -1
        dragDecoration = null
    }

    function invalidateDock() {
        ++interactionEpoch
        hoverClearDelay.stop()
        hoveredIndex = -1
        stopReorder()
        if (popupOwner) popupOwner.dismissDock()
    }

    Connections {
        target: virtualDesktopInfo
        function onCurrentDesktopChanged() { root.invalidateDock() }
    }
    Connections {
        target: activityInfo
        function onCurrentActivityChanged() { root.invalidateDock() }
    }
    Connections {
        target: tasksModel
        function onModelAboutToBeReset() { root.invalidateDock() }
        function onLayoutAboutToBeChanged() { root.invalidateDock() }
        function onRowsAboutToBeMoved() { root.invalidateDock() }
        function onRowsAboutToBeRemoved() { if (root.dragActive) root.invalidateDock() }
        function onRowsAboutToBeInserted() { if (root.dragActive) root.invalidateDock() }
    }

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property int  iconSize:          plasmoid.configuration.iconSize
    readonly property int  iconSpacing:       plasmoid.configuration.iconSpacing
    readonly property int  cornerRadius:      plasmoid.configuration.cornerRadius
    readonly property int  paddingH:          plasmoid.configuration.paddingHorizontal
    readonly property int  paddingV:          plasmoid.configuration.paddingVertical
    readonly property real hoverScale:        plasmoid.configuration.hoverScale
    readonly property real backgroundOpacity: plasmoid.configuration.backgroundOpacity
    readonly property int  hoverLift:         plasmoid.configuration.hoverLift

    property int hoveredIndex: -1

    Timer {
        id: hoverClearDelay
        interval: 60
        repeat:   false
        onTriggered: root.hoveredIndex = -1
    }

    // ── Launcher management ───────────────────────────────────────────────────
    function removeLauncher(url) {
        const key = root.normalizeLauncherUrl(String(url))
        const list = plasmoid.configuration.pinnedLaunchers
            .filter(l => root.normalizeLauncherUrl(String(l)) !== key)
        plasmoid.configuration.pinnedLaunchers = list
    }

    readonly property var applicationDirs: StandardPaths.standardLocations(StandardPaths.ApplicationsLocation)

    // Keep custom files distinct even if their directory is also named applications.
    function normalizeLauncherUrl(str) {
        if (!str.startsWith("file:///") || !str.endsWith(".desktop")) return str
        const split = str.lastIndexOf("/")
        const directory = str.slice(0, split)
        return applicationDirs.some(dir => String(dir) === directory)
            ? "applications:" + str.slice(split + 1) : str
    }

    function addLauncher(url) {
        const str  = root.normalizeLauncherUrl(url.toString())
        const list = plasmoid.configuration.pinnedLaunchers
        if (!list.some(l => root.normalizeLauncherUrl(l.toString()) === str))
            plasmoid.configuration.pinnedLaunchers = [...list, str]
    }

    // Match existing application shortcuts with their running tasks.
    function migrateLauncherUrls() {
        const list = plasmoid.configuration.pinnedLaunchers
        let changed = false
        const out = list.map(u => {
            const s = u.toString()
            const n = root.normalizeLauncherUrl(s)
            if (n !== s) changed = true
            return n
        })
        if (changed) plasmoid.configuration.pinnedLaunchers = out
    }

    Component.onCompleted: migrateLauncherUrls()

    // Moves item at 'from' to 'to': visual update via model + config save for persistence
    function reorderLaunchers(from, to) {
        if (from === to || from < 0 || to < 0 || from >= iconCount || to >= iconCount) return

        // 1. Reorder inside the model (SortManual exposes this API)
        tasksModel.move(from, to)

        // 2. syncLaunchers() updates the model's internal launcherList to reflect
        //    the new order — without this, the move() is purely visual and the
        //    persisted launcherList stays out of sync.
        tasksModel.syncLaunchers()

        // 3. Save the now-synced order to config
        Qt.callLater(() => {
            const synced = tasksModel.launcherList
            const pins = plasmoid.configuration.pinnedLaunchers
            const keys = list => Array.from(list, url => root.normalizeLauncherUrl(String(url))).sort()
            if (JSON.stringify(keys(synced)) === JSON.stringify(keys(pins)))
                plasmoid.configuration.pinnedLaunchers = synced
        })
    }

    // ── Drag-reorder state ────────────────────────────────────────────────────
    property bool dragActive:     false
    property int  dragFromIndex:  -1
    property int  dragToIndex:    -1
    property real dragGhostX:     0
    property var  dragDecoration: null

    // tasksModel is defined at root level — always in scope, same count as icons shown
    readonly property int iconCount: tasksModel.count

    // File picker
    FileDialog {
        id: addAppDialog
        title:         i18n("Add application to dock")
        currentFolder: "file:///usr/share/applications"
        nameFilters:   ["Applications (*.desktop)", "All files (*)"]
        onAccepted:    root.addLauncher(selectedFile)
    }

    // ── Parent panel discovery ────────────────────────────────────────────────
    property var panelElement: {
        let c = root.parent
        while (c) {
            if (c.hasOwnProperty("floating")) return c
            c = c.parent
        }
        return null
    }

    // Plasma 6 ContainmentItem class name in toString() can vary; match any "Containment…QML" shape
    property var containmentItem: {
        let c = root.parent
        while (c) {
            const s = c.toString()
            if (s.includes("Containment") && s.includes("QML")) return c
            c = c.parent
        }
        return null
    }

    // ── Panel configuration ───────────────────────────────────────────────────
    function buildKwinScript() {
        const id = Plasmoid.containment.id
        // Panel must fit: magnified icon + vertical padding + the upward hover lift.
        const h  = Math.ceil(root.iconSize * root.hoverScale) + root.paddingV * 2 + root.hoverLift
        return `var p = panelById(${id}); if (p) { p.floating = true; p.alignment = "center"; p.lengthMode = "fit"; p.location = "bottom"; p.hiding = "dodgewindows"; p.height = ${h}; }`
    }

    function applyPanelStyle() {
        // 1. Our applet's own backgroundHints — already set declaratively above.

        // 2. ContainmentItem backgroundHints — Qt.binding makes this persistent so
        //    Panel.qml's imagePath check (containment.plasmoid.backgroundHints === NoBackground)
        //    stays satisfied even if the framework tries to re-evaluate.
        if (containmentItem) {
            containmentItem.Plasmoid.backgroundHints =
                Qt.binding(() => PlasmaCore.Types.NoBackground)
        }

        // 3. Directly override the imagePath on every KSvg.FrameSvgItem in the panel
        //    view. Qt.binding(() => "") permanently replaces the Panel.qml binding so
        //    the SVG is never drawn regardless of panelOpacity / floatingness state.
        if (panelElement) {
            for (const child of panelElement.children) {
                if (child && typeof child.imagePath !== "undefined")
                    child.imagePath = Qt.binding(() => "")
            }
        }

        // 4. KWin script: floating / dodge / center / fit
        shellRunner.exec(
            `gdbus call --session --dest org.kde.plasmashell --object-path /PlasmaShell --method org.kde.PlasmaShell.evaluateScript '${buildKwinScript()}'`
        )
    }

    onPanelElementChanged:    { if (panelElement)    Qt.callLater(applyPanelStyle) }
    onContainmentItemChanged: { if (containmentItem) Qt.callLater(applyPanelStyle) }

    // Multiple attempts — the containment / panel tree may not be fully ready at t=0
    Timer { interval: 800;  running: true; repeat: false; onTriggered: root.applyPanelStyle() }
    Timer { interval: 2000; running: true; repeat: false; onTriggered: root.applyPanelStyle() }
    Timer { interval: 5000; running: true; repeat: false; onTriggered: root.applyPanelStyle() }

    P5Support.DataSource {
        id: shellRunner
        engine: "executable"
        connectedSources: []
        function exec(cmd) { connectSource(cmd) }
        onNewData: (source, _data) => disconnectSource(source)
    }

    // ── Task model ────────────────────────────────────────────────────────────
    TaskManager.VirtualDesktopInfo { id: virtualDesktopInfo }
    TaskManager.ActivityInfo      { id: activityInfo }

    TaskManager.TasksModel {
        id: tasksModel
        sortMode:  TaskManager.TasksModel.SortManual
        groupMode: TaskManager.TasksModel.GroupApplications
        // When true, a running window adopts the sort position of its launcher
        // instead of being appended at the end. Default is false — without this
        // an app jumps to the last index when opened.
        launchInPlace:    true
        // separateLaunchers=false also implicitly enables launch-in-place behaviour
        // and lets launcher/window groups occupy a single slot under SortManual.
        separateLaunchers: false
        virtualDesktop: virtualDesktopInfo.currentDesktop
        activity:       activityInfo.currentActivity
        filterByVirtualDesktop: true
        filterByActivity:       true
        filterMinimized:        false
        launcherList: plasmoid.configuration.pinnedLaunchers
    }

    // ── Dock UI ───────────────────────────────────────────────────────────────
    fullRepresentation: Item {
        id: dock

        Layout.preferredWidth:  iconRow.implicitWidth  + 2 * root.paddingH
        Layout.preferredHeight: iconRow.implicitHeight + 2 * root.paddingV
        implicitWidth:  Layout.preferredWidth
        implicitHeight: Layout.preferredHeight

        Rectangle {
            anchors.fill: parent
            radius:       root.cornerRadius
            color:        Qt.rgba(0x1c / 255, 0x1e / 255, 0x24 / 255, root.backgroundOpacity)
            antialiasing: true
        }

        RowLayout {
            id: iconRow
            anchors.centerIn: parent
            spacing: root.iconSpacing

            Repeater {
                model: tasksModel
                delegate: TaskIcon {
                    id: iconDelegate
                    taskModel:     tasksModel
                    taskIndex:     index
                    baseSize:      root.iconSize
                    maxScale:      root.hoverScale
                    hoverLift:     root.hoverLift
                    hoveredIndex:  root.hoveredIndex
                    launcherUrl:   String(model.LauncherUrlWithoutIcon || model.LauncherUrl || "")

                    decoration:    model.decoration
                    isLauncher:    model.IsLauncher    ?? false
                    isWindow:      model.IsWindow      ?? false
                    isActive:      model.IsActive      ?? false
                    isMinimized:   model.IsMinimized   ?? false
                    isGroupParent: model.IsGroupParent ?? false
                    appName:       model.AppName || model.display || ""

                    // Dim the slot while this icon is being dragged out of it
                    opacity: root.dragActive && root.dragFromIndex === index ? 0.2 : (dragMode === 2 ? 0.4 : 1.0)

                    onHoverEntered:  { hoverClearDelay.stop(); root.hoveredIndex = index }
                    onHoverExited:   if (root.hoveredIndex === index) hoverClearDelay.restart()

                    childCount: model.ChildCount ?? 0
                    dockHost: root
                    dockEdge: plasmoid.location
                    canLaunch: model.CanLaunchNewInstance ?? true
                    canMinimize: model.IsMinimizable ?? true
                    canMaximize: model.IsMaximizable ?? true
                    canClose: model.IsClosable ?? true
                    isMaximized: model.IsMaximized ?? false
                    taskIds: model.WinIdList
                    taskTitle: String(model.display || i18n("Window"))

                    pinned: plasmoid.configuration.pinnedLaunchers.some(
                        u => root.normalizeLauncherUrl(u.toString())
                          === root.normalizeLauncherUrl(launcherUrl)
                    )

                    onPinRequested: function(url) {
                        root.addLauncher(url)
                    }

                    onRemoveRequested: function(url) { root.removeLauncher(url) }

                    onReorderStarted: {
                        root.dragActive     = true
                        root.dragFromIndex  = index
                        root.dragToIndex    = index
                        root.dragDecoration = decoration
                    }
                    onReorderMoved: function(mouseLocalX) {
                        if (!root.dragActive || index !== root.dragFromIndex) return
                        const iconRowX = x + mouseLocalX
                        root.dragGhostX = root.paddingH + iconRowX
                        const slot = Math.max(1, root.iconSize + root.iconSpacing)
                        const di = Math.round((iconRowX - root.iconSize * 0.5) / slot)
                        root.dragToIndex = Math.max(0, Math.min(root.iconCount - 1, di))
                    }
                    onReorderEnded: {
                        const from = root.dragFromIndex
                        const to = root.dragToIndex
                        root.stopReorder()
                        if (from === index) root.reorderLaunchers(from, to)
                    }
                }
            }

            // ── Settings gear + Add-launcher buttons ──────────────────────────
            Item {
                readonly property int btnSize: Math.round(root.iconSize * 0.44)
                implicitWidth:  Math.round(root.iconSize * 0.55)
                implicitHeight: root.iconSize

                // Gear icon — top half
                Kirigami.Icon {
                    anchors {
                        top:              parent.top
                        horizontalCenter: parent.horizontalCenter
                    }
                    width:  parent.btnSize
                    height: parent.btnSize
                    source:  "configure"
                    opacity: settingsBtn.containsMouse ? 1.0 : 0.45
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    id: settingsBtn
                    anchors.top:              parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    width:  parent.btnSize
                    height: parent.btnSize
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onPressed: if (root.popupOwner) root.popupOwner.dismissDock()
                    onClicked: {
                        // Emit configureRequested on the panel containment,
                        // passing our applet — Plasma 6 native way to open the configure dialog
                        Plasmoid.containment.configureRequested(Plasmoid)
                    }
                }

                // Add-launcher icon — bottom half
                Kirigami.Icon {
                    anchors {
                        bottom:           parent.bottom
                        horizontalCenter: parent.horizontalCenter
                    }
                    width:  parent.btnSize
                    height: parent.btnSize
                    source:  "list-add"
                    opacity: addBtn.containsMouse ? 1.0 : 0.45
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    id: addBtn
                    anchors.bottom:           parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width:  parent.btnSize
                    height: parent.btnSize
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onPressed: if (root.popupOwner) root.popupOwner.dismissDock()
                    onClicked:    addAppDialog.open()
                }


            }
        }

        // ── Drag ghost — floating icon that follows the mouse ─────────────────
        Kirigami.Icon {
            visible: root.dragActive
            x:       root.dragGhostX - width / 2
            y:       (dock.height - height) / 2
            width:   root.iconSize
            height:  root.iconSize
            source:  root.dragDecoration
            opacity: 0.75
            z:       10
        }

        // ── Drop indicator — vertical bar, position driven by dragToIndex ────────
        Rectangle {
            id: dropBar
            visible: root.dragActive
            x:      root.paddingH + Math.max(0, root.dragToIndex) * (root.iconSize + root.iconSpacing) - width / 2
            y:      (dock.height - height) / 2
            width:  3
            height: root.iconSize * 0.9
            radius: 1
            color:  "#ffffff"
            opacity: 0.9
            z:      10
        }
    }
}
