import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "omarchy.workspaces"

  // Every monitor has workspaces 1-10 of its own, which Hyprland numbers in a
  // block of ten per monitor: 1-10, 11-20, and so on (see
  // default/hypr/monitor-workspaces.lua). Each bar shows its own monitor's block,
  // numbered 1-10, and the one that monitor shows, whichever monitor has focus.
  readonly property int slots: 10

  readonly property var monitor: {
    var window = root.QsWindow.window
    var screen = window ? window.screen : null
    return screen ? Hyprland.monitorFor(screen) : Hyprland.focusedMonitor
  }
  readonly property string monitorName: root.monitor ? root.monitor.name : ""

  // Connector -> block, from the file Hyprland keeps them in.
  property var blocks: ({})

  function readBlocks(text) {
    var next = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    root.blocks = next
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitor-workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readBlocks(text())
    onLoadFailed: root.readBlocks("")
  }

  function blockOf(id) {
    return Math.floor((id - 1) / root.slots)
  }

  function slotOf(id) {
    return (id - 1) % root.slots + 1
  }

  function activeWorkspaceId() {
    return root.monitor && root.monitor.activeWorkspace ? root.monitor.activeWorkspace.id : -1
  }

  // Until Hyprland has written the file, the workspace a monitor shows is in
  // its own block.
  readonly property int block: {
    var block = root.blocks[root.monitorName]
    if (block !== undefined) return block
    var active = root.activeWorkspaceId()
    return active > 0 ? root.blockOf(active) : 0
  }

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === id) return values[i]
    }

    return null
  }

  // The first five of the monitor's own, and any of the rest that exist. After
  // them come workspaces that are only visiting: those of a monitor that is
  // unplugged, which had no room to join this one's.
  function workspaceIds() {
    var base = root.block * root.slots
    var ids = [base + 1, base + 2, base + 3, base + 4, base + 5]
    var guests = []
    var values = Hyprland.workspaces.values

    for (var i = 0; i < values.length; i++) {
      var id = values[i].id
      if (id <= 0) continue
      if (root.blockOf(id) === root.block) {
        if (ids.indexOf(id) === -1) ids.push(id)
      } else if (values[i].monitor && values[i].monitor.name === root.monitorName) {
        guests.push(id)
      }
    }

    ids.sort(function(left, right) { return left - right })
    guests.sort(function(left, right) { return left - right })
    return ids.concat(guests)
  }

  function dispatch(expression) {
    if (root.bar) root.bar.run("hyprctl dispatch " + Util.shellQuote(expression))
  }

  function focusWorkspace(id) {
    if (root.blockOf(id) === root.block) {
      root.dispatch("o.workspaces.focus(" + root.slotOf(id) + ", \"" + root.monitorName + "\")")
    } else {
      root.dispatch("hl.dsp.focus({ workspace = \"" + id + "\" })")
    }
  }

  // A wheel notch moves one entry along the row, and a touchpad adds up its
  // smaller deltas until they make a notch's worth.
  property real wheelAccumulator: 0

  function scrollWorkspaces(delta) {
    var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
    root.wheelAccumulator = wheel.remainder
    if (wheel.steps === 0) return

    // Holds at either end rather than wrapping, so a touchpad swipe that runs
    // long stops on the last workspace.
    var ids = root.workspaceIds()
    var index = ids.indexOf(root.activeWorkspaceId())
    if (index === -1) return
    var target = ids[Util.clamp(index - wheel.steps, 0, ids.length - 1)]
    if (target !== ids[index]) root.focusWorkspace(target)
  }

  // The workspace each monitor shows carries its layout: a square tiles, a
  // circle scrolls, and a triangle floats. Clicking it cycles to the next one,
  // as Super + L does.
  property string activeMode: "dwindle"
  property bool modeStale: false

  function modeGlyph(mode) {
    if (mode === "scrolling") return "󰝥"
    if (mode === "floating") return "󰔶"
    return "󱓻"
  }

  // A layout only changes through the layout commands, which ask for a refresh,
  // or a config reload, so each workspace's mode is read once and cached rather
  // than running the script on every workspace switch.
  property var modeCache: ({})
  property int modeGeneration: 0
  property int modeProcWorkspace: -1
  property int modeProcGeneration: 0

  function showActiveMode() {
    var mode = root.modeCache[root.activeWorkspaceId()]
    if (mode !== undefined) root.activeMode = mode
    else readMode()
  }

  function readMode() {
    if (modeProc.running) {
      root.modeStale = true
      return
    }
    var id = root.activeWorkspaceId()
    if (id === -1) return
    root.modeProcWorkspace = id
    root.modeProcGeneration = root.modeGeneration
    modeProc.command = ["omarchy-hyprland-workspace-layout-current", String(id)]
    modeProc.running = true
  }

  function refresh() {
    root.modeCache = ({})
    root.modeGeneration++
    readMode()
  }

  // The layout commands act on the focused workspace, so a click on another
  // monitor's bar focuses that monitor first.
  function cycleLayout() {
    if (!root.bar) return
    var command = "omarchy-hyprland-workspace-layout-toggle"
    if (root.monitor && !root.monitor.focused) {
      command = "hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ monitor = \"" + root.monitorName + "\" })") + " >/dev/null && " + command
    }
    root.bar.run(command)
  }

  Component.onCompleted: refresh()
  onMonitorChanged: root.showActiveMode()

  Connections {
    target: root.monitor
    function onActiveWorkspaceChanged() { root.showActiveMode() }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "configreloaded") root.refresh()
      // Quickshell credits every workspace switch to the focused monitor, as
      // the event doesn't say which one switched, and misses the workspace a
      // monitor falls back to when its own is moved away. Moving workspaces
      // between monitors switches the others, so ask Hyprland for the truth.
      // A workspace that changes number is only learned by asking too. Every
      // bar shares what Hyprland answers, so one asks after a plain switch.
      var switched = name === "workspacev2" && root.monitor !== null && root.monitor.focused
      if (switched || name === "moveworkspacev2" || name === "changeworkspaceid") {
        Hyprland.refreshMonitors()
        Hyprland.refreshWorkspaces()
      }
    }
  }

  Process {
    id: modeProc
    stdout: StdioCollector {
      onStreamFinished: {
        var mode = text.trim()
        // A read that started before a refresh may predate the change.
        if (!mode || root.modeProcGeneration !== root.modeGeneration) return
        root.modeCache[root.modeProcWorkspace] = mode
        if (root.modeProcWorkspace === root.activeWorkspaceId()) root.activeMode = mode
      }
    }
    onExited: {
      if (!root.modeStale) return
      root.modeStale = false
      // Deferred: the process still reports running while it signals exit.
      Qt.callLater(root.showActiveMode)
    }
  }

  // Super + L and the default layout change the mode without a focus change,
  // so they ask every bar to read it again.
  ShellIpc {
    target: "omarchy.workspaces"

    function refresh(): void { root.broadcast("refresh") }
  }

  readonly property real trailingGap: root.vertical ? 0 : Style.spaceReal(1.5)

  implicitWidth: grid.implicitWidth + trailingGap
  implicitHeight: grid.implicitHeight

  // The slot this monitor shows, as an index into the row below.
  readonly property int activeIndex: {
    if (root.monitor === null) return -1
    return root.workspaceIds().indexOf(root.activeWorkspaceId())
  }

  // Rubber Dock: the highlight is a pill with two sides that spring on their own.
  // The side facing the move is stiff and arrives first, the far side is lazy and
  // catches up, so the pill stretches across the gap and, keeping its area,
  // squashes across its short axis before it settles.
  //
  // Springs run on the model the source component uses (a = -k * dx - c * v,
  // mass 1) and carry its tokens unchanged:
  //   --dock-lead:  640 38   the side that leads the move
  //   --dock-trail: 150 16   the side that lags, this is what makes the stretch
  Rectangle {
    id: marker
    z: -1

    // Bound through `count` too: itemAt() itself notifies nothing, so a binding
    // that only reads the index stays null from before the row was built.
    readonly property var slotItem: {
      var count = repeater.count
      return root.activeIndex >= 0 && root.activeIndex < count ? repeater.itemAt(root.activeIndex) : null
    }
    readonly property color tint: root.bar ? root.bar.barForeground : Commons.Color.foreground

    readonly property real leadSpring: 640
    readonly property real leadDamping: 38
    readonly property real trailSpring: 150
    readonly property real trailDamping: 16

    // A vertical bar stacks the row, so the pill travels down instead of across.
    readonly property bool across: !root.vertical
    readonly property real baseLength: !slotItem ? 1 : (across ? slotItem.width : slotItem.height)
    readonly property real crossBase: !slotItem ? root.barSize : (across ? slotItem.height : slotItem.width)

    // The resting sides of the slot this monitor shows, along the row's axis.
    readonly property real targetStart: !slotItem ? 0 : (across ? grid.x + slotItem.x : grid.y + slotItem.y)
    readonly property real targetEnd: targetStart + baseLength

    // The sides the springs chase, and the side the move is heading to.
    property real edgeStart: 0
    property real edgeEnd: 0
    property real startVelocity: 0
    property real endVelocity: 0
    property bool movingForward: true
    // The first placement is a position, not a move: springs only start after it.
    property bool placed: false

    readonly property bool atRest: Math.abs(edgeStart - targetStart) < 0.2
      && Math.abs(edgeEnd - targetEnd) < 0.2
      && Math.abs(startVelocity) < 3 && Math.abs(endVelocity) < 3

    // The stretched length, and the area-preserving squash it gives the other axis.
    readonly property real length: Math.max(edgeEnd - edgeStart, baseLength * 0.66)
    readonly property real girth: crossBase * Math.min(1.1, Math.max(0.66, 1 / Math.sqrt(length / baseLength)))

    function place() {
      if (!slotItem) {
        placed = false
        ticker.stop()
        return
      }
      // Reducing motion drops the travel rather than softening it.
      if (!placed || Style.reduceMotion) {
        edgeStart = targetStart
        edgeEnd = targetEnd
        startVelocity = 0
        endVelocity = 0
        placed = true
        return
      }
      movingForward = (targetStart + targetEnd) >= (edgeStart + edgeEnd)
      ticker.running = true
    }

    onTargetStartChanged: place()
    onTargetEndChanged: place()

    // The source component steps its springs four times a frame, with the frame
    // delta capped at a thirtieth of a second. Integrating it the same way keeps
    // the motion identical and a stalled frame from flinging the pill away.
    function advance(frameSeconds) {
      var dt = Math.min(frameSeconds, 1 / 30)
      if (!(dt > 0)) return
      var sk = movingForward ? trailSpring : leadSpring
      var sc = movingForward ? trailDamping : leadDamping
      var ek = movingForward ? leadSpring : trailSpring
      var ec = movingForward ? leadDamping : trailDamping
      var h = dt / 4
      for (var i = 0; i < 4; i++) {
        startVelocity += (-sk * (edgeStart - targetStart) - sc * startVelocity) * h
        edgeStart += startVelocity * h
        endVelocity += (-ek * (edgeEnd - targetEnd) - ec * endVelocity) * h
        edgeEnd += endVelocity * h
      }
      if (atRest) ticker.stop()
    }

    FrameAnimation {
      id: ticker
      running: false
      onTriggered: marker.advance(frameTime)
    }

    x: !slotItem ? 0 : (across ? edgeStart : slotItem.x + (slotItem.width - width) / 2)
    y: !slotItem ? 0 : (across ? slotItem.y + (slotItem.height - height) / 2 : edgeStart)
    width: across ? length : girth
    height: across ? girth : length
    radius: Math.min(Style.cornerRadius, Math.min(width, height) / 2)
    color: Qt.rgba(tint.r, tint.g, tint.b, 0.14)
    opacity: slotItem ? 1 : 0

    Behavior on opacity {
      NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
    }

    // The underline rides the pill, so it stretches and squashes with it.
    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.leftMargin: Style.space(4)
      anchors.rightMargin: Style.space(4)
      anchors.bottomMargin: Style.space(3)
      height: Math.max(2, Style.space(2))
      radius: height / 2
      color: Commons.Color.accent
    }
  }

  GridLayout {
    id: grid
    anchors.fill: parent
    anchors.rightMargin: root.trailingGap
    columns: root.vertical ? 1 : root.workspaceIds().length
    columnSpacing: root.vertical ? 0 : Style.space(1)
    rowSpacing: root.vertical ? Style.space(2) : 0

    Repeater {
      id: repeater
      model: root.workspaceIds()

      WidgetButton {
        required property int modelData

        readonly property var workspace: root.workspaceById(modelData)
        readonly property bool occupied: workspace !== null && workspace.toplevels.values.length > 0
        readonly property bool shown: root.monitor !== null && root.monitor.activeWorkspace !== null && root.monitor.activeWorkspace.id === modelData
        readonly property int slot: root.slotOf(modelData)
        readonly property bool firstGuest: root.blockOf(modelData) !== root.block && index > 0 && root.blockOf(root.workspaceIds()[index - 1]) === root.block
        required property int index

        // A gap sets visiting workspaces apart from the monitor's own.
        Layout.leftMargin: firstGuest && !root.vertical ? Style.space(6) : 0
        Layout.topMargin: firstGuest && root.vertical ? Style.space(6) : 0

        bar: root.bar
        text: shown ? root.modeGlyph(root.activeMode) : (slot === root.slots ? "0" : String(slot))
        opacity: occupied || shown ? 1 : 0.5
        horizontalMargin: 6
        verticalPadding: 6
        fixedWidth: root.vertical ? root.barSize : Style.space(20)
        fixedHeight: root.barSize
        onPressed: function() {
          if (shown) root.cycleLayout()
          else root.focusWorkspace(modelData)
        }
        onWheelMoved: function(delta) { root.scrollWorkspaces(delta) }
      }
    }
  }
}
