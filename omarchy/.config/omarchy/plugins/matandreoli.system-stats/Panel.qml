import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "matandreoli.system-stats"
  ipcTarget: "matandreoli.system-stats"

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool isVertical: bar ? bar.vertical : false
  readonly property int slotSize: bar ? bar.barSize : Style.bar.sizeHorizontal
  readonly property color foreground: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color cardText: Commons.Color.popups.text
  readonly property color cardMuted: Util.alpha(cardText, 0.60)
  readonly property color track: Util.alpha(cardText, 0.10)

  // Each metric can be turned off from the widget's inline shell.json entry.
  readonly property bool showCpu: setting("showCpu", true) !== false
  readonly property bool showMemory: setting("showMemory", true) !== false
  readonly property bool showDisk: setting("showDisk", true) !== false
  readonly property bool showAny: showCpu || showMemory || showDisk

  // Live samples. CPU is a delta between two reads, so the first poll only
  // seeds `previousCpu` and the bar shows "--" for one interval.
  property var previousCpu: null
  property int cpuPercent: 0
  property bool cpuReady: false
  property var corePercent: []
  property var memory: ({ total: 0, used: 0, cached: 0, free: 0, available: 0 })
  property var disks: []

  readonly property var rootDisk: Model.rootDisk(disks)
  readonly property int diskPercent: rootDisk ? rootDisk.percent : 0
  readonly property real memoryUsedRatio: memory.total > 0 ? memory.used / memory.total : 0
  readonly property real memoryCachedRatio: memory.total > 0 ? memory.cached / memory.total : 0
  readonly property int sampleSeconds: 2

  // Bars fill in when the card opens. Each section starts a beat after the
  // one above it, so the card reads top to bottom instead of snapping to its
  // numbers; after the reveal, the same bars animate live updates.
  property real cpuReveal: 0
  property real memoryReveal: 0
  property real diskReveal: 0

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Component.onCompleted: {
    refreshCpuAndMemory()
    refreshDisks()
  }

  function percentText(value) {
    return Commons.I18n.formatNumber(value, 0) + "%"
  }

  function byteText(bytes) {
    var parts = Model.byteParts(bytes)
    return Commons.I18n.formatNumber(parts.value, parts.decimals) + " " + parts.unit
  }

  function applyProc(text) {
    var cpu = Model.parseCpu(text)
    if (cpu.total) {
      root.cpuPercent = Model.cpuUsage(root.previousCpu ? root.previousCpu.total : null, cpu.total)
      root.corePercent = Model.coreUsage(root.previousCpu, cpu)
      root.cpuReady = root.previousCpu !== null
      root.previousCpu = cpu
    }

    var mem = Model.parseMemory(text)
    if (mem.total > 0) root.memory = mem
  }

  function applyDisks(text) {
    root.disks = Model.parseDisks(text)
  }

  function refreshCpuAndMemory() {
    if (!procProcess.running) procProcess.running = true
  }

  function refreshDisks() {
    if (!diskProcess.running) diskProcess.running = true
  }

  ParallelAnimation {
    id: barsReveal

    NumberAnimation {
      target: root
      property: "cpuReveal"
      from: 0
      to: 1
      duration: Style.duration(280)
      easing.type: Easing.Bezier
      easing.bezierCurve: Style.easeOut
    }

    SequentialAnimation {
      PauseAnimation { duration: Style.duration(40) }
      NumberAnimation {
        target: root
        property: "memoryReveal"
        from: 0
        to: 1
        duration: Style.duration(280)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    SequentialAnimation {
      PauseAnimation { duration: Style.duration(80) }
      NumberAnimation {
        target: root
        property: "diskReveal"
        from: 0
        to: 1
        duration: Style.duration(280)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
  }

  Connections {
    target: root
    function onOpenedChanged() {
      if (!root.opened) {
        barsReveal.stop()
        return
      }
      root.cpuReveal = 0
      root.memoryReveal = 0
      root.diskReveal = 0
      barsReveal.restart()
    }
  }

  Timer {
    id: procTimer
    interval: root.sampleSeconds * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refreshCpuAndMemory()
  }

  Timer {
    id: diskTimer
    interval: 30000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refreshDisks()
  }

  // /proc/stat and /proc/meminfo concatenate cleanly: the parsers pick the
  // lines they know and ignore the rest.
  Process {
    id: procProcess
    command: ["cat", "/proc/stat", "/proc/meminfo"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyProc(text)
    }
  }

  // Root, home and boot cover the usual local filesystems; duplicate devices
  // are collapsed by the parser. A missing mount only fails its own row.
  Process {
    id: diskProcess
    command: ["df", "-B1", "-P", "/", "/home", "/boot"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyDisks(text)
    }
  }

  WidgetButton {
    id: button
    bar: root.bar
    hasVisualContent: true
    labelVisible: false
    visible: root.showAny
    fixedWidth: root.isVertical ? root.slotSize : barRow.implicitWidth + Style.space(14)
    fixedHeight: root.isVertical ? barColumn.implicitHeight + Style.space(8) : -1
    tooltipText: root.opened ? "" : strings.t("tooltip")

    onPressed: function(button) {
      if (button === Qt.LeftButton) {
        root.toggle()
      } else if (button === Qt.RightButton) {
        root.refreshCpuAndMemory()
        root.refreshDisks()
      }
    }

    RowLayout {
      id: barRow
      anchors.centerIn: parent
      visible: !root.isVertical
      spacing: Style.space(9)
      LayoutMirroring.enabled: Commons.I18n.rightToLeft
      LayoutMirroring.childrenInherit: true

      RowLayout {
        visible: root.showCpu
        spacing: Style.space(4)
        Text {
          Layout.alignment: Qt.AlignVCenter
          textFormat: Text.PlainText
          text: "\uf4bc"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.bar.iconFont
          renderType: Text.NativeRendering
        }
        Text {
          Layout.alignment: Qt.AlignVCenter
          textFormat: Text.PlainText
          text: root.cpuReady ? root.percentText(root.cpuPercent) : "--"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          renderType: Text.NativeRendering
        }
      }

      RowLayout {
        visible: root.showMemory
        spacing: Style.space(4)
        Text {
          Layout.alignment: Qt.AlignVCenter
          textFormat: Text.PlainText
          text: "\uf233"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.bar.iconFont
          renderType: Text.NativeRendering
        }
        Text {
          Layout.alignment: Qt.AlignVCenter
          textFormat: Text.PlainText
          text: root.percentText(Model.percent(root.memory.used, root.memory.total))
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          renderType: Text.NativeRendering
        }
      }

      RowLayout {
        visible: root.showDisk
        spacing: Style.space(4)
        Text {
          Layout.alignment: Qt.AlignVCenter
          textFormat: Text.PlainText
          text: "\uf0a0"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.bar.iconFont
          renderType: Text.NativeRendering
        }
        Text {
          Layout.alignment: Qt.AlignVCenter
          textFormat: Text.PlainText
          text: root.rootDisk ? root.percentText(root.diskPercent) : "--"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          renderType: Text.NativeRendering
        }
      }
    }

    Column {
      id: barColumn
      anchors.centerIn: parent
      visible: root.isVertical
      width: root.slotSize
      spacing: Style.space(5)

      Column {
        visible: root.showCpu
        width: parent.width
        spacing: 0
        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: "\uf4bc"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.bar.iconFont - 1
          renderType: Text.NativeRendering
        }
        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: root.cpuReady ? root.percentText(root.cpuPercent) : "--"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall - 2
          renderType: Text.NativeRendering
        }
      }

      Column {
        visible: root.showMemory
        width: parent.width
        spacing: 0
        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: "\uf233"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.bar.iconFont - 1
          renderType: Text.NativeRendering
        }
        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: root.percentText(Model.percent(root.memory.used, root.memory.total))
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall - 2
          renderType: Text.NativeRendering
        }
      }

      Column {
        visible: root.showDisk
        width: parent.width
        spacing: 0
        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: "\uf0a0"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.bar.iconFont - 1
          renderType: Text.NativeRendering
        }
        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: root.rootDisk ? root.percentText(root.diskPercent) : "--"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall - 2
          renderType: Text.NativeRendering
        }
      }
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(338))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    // A third-party widget sees only its own click targets through the scoped
    // bar API, so KeyboardPanel cannot forward a click on a neighbouring icon.
    // Keep the bar strip outside the overlay's input region instead: the bar
    // receives that click itself and switches panels in one click, as it does
    // for the built-in widgets.
    mask: Region {
      x: panel.barPos === "left" ? panel.barThickness : 0
      y: panel.barPos === "top" ? panel.barThickness : 0
      width: Math.max(0, panel.screenW - ((panel.barPos === "left" || panel.barPos === "right") ? panel.barThickness : 0))
      height: Math.max(0, panel.screenH - ((panel.barPos === "top" || panel.barPos === "bottom") ? panel.barThickness : 0))
    }

    content: PanelKeyCatcher {
      id: keyCatcher
      implicitHeight: cardColumn.implicitHeight

      onCloseRequested: root.close()
      onTextKey: function(text, modifiers) {
        if (text === "r" || text === "R") {
          root.refreshCpuAndMemory()
          root.refreshDisks()
        }
      }

      Column {
        id: cardColumn
        width: parent ? parent.width : 0
        spacing: Style.space(12)

        // ---- header -------------------------------------------------------

        Item {
          width: parent.width
          implicitHeight: Math.max(titleText.implicitHeight, liveRow.implicitHeight)

          Text {
            id: titleText
            textFormat: Text.PlainText
            text: strings.t("card.title")
            color: root.cardText
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            font.bold: true
            renderType: Text.NativeRendering
          }

          Row {
            id: liveRow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(5)

            Rectangle {
              width: 5
              height: 5
              radius: 2.5
              color: root.cardText
              y: Math.round((parent.height - height) / 2)
            }

            Text {
              textFormat: Text.PlainText
              text: strings.t("card.live").arg(Commons.I18n.formatNumber(root.sampleSeconds, 0))
              color: root.cardMuted
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall - 1
              renderType: Text.NativeRendering
            }
          }
        }

        Rectangle {
          width: parent.width
          height: 1
          color: Util.alpha(root.cardText, 0.10)
        }

        // ---- CPU ----------------------------------------------------------

        Column {
          width: parent.width
          visible: root.showCpu
          spacing: Style.space(6)

          Item {
            width: parent.width
            implicitHeight: Math.max(cpuLabel.implicitHeight, cpuValue.implicitHeight)

            Row {
              id: cpuLabel
              spacing: Style.space(6)

              Text {
                textFormat: Text.PlainText
                text: "\uf4bc"
                color: root.cardText
                font.family: root.fontFamily
                font.pixelSize: Style.bar.iconFont
                renderType: Text.NativeRendering
              }

              Text {
                textFormat: Text.PlainText
                text: strings.t("cpu.label")
                color: root.cardMuted
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                renderType: Text.NativeRendering
              }
            }

            Text {
              id: cpuValue
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.cpuReady
                ? root.percentText(root.cpuPercent) + " · "
                  + strings.tn("cpu.threads", root.corePercent.length)
                      .arg(Commons.I18n.formatNumber(root.corePercent.length, 0))
                : "--"
              color: root.cardText
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              renderType: Text.NativeRendering
            }
          }

          Grid {
            id: coreGrid
            width: parent.width
            columns: root.corePercent.length > 8 ? 4 : Math.max(1, root.corePercent.length)
            columnSpacing: Style.space(10)
            rowSpacing: Style.space(5)
            visible: root.corePercent.length > 0

            Repeater {
              model: root.corePercent.length

              RowLayout {
                width: Math.floor((coreGrid.width - coreGrid.columnSpacing * (coreGrid.columns - 1)) / coreGrid.columns)
                spacing: Style.space(5)

                Rectangle {
                  Layout.fillWidth: true
                  Layout.preferredHeight: Style.space(3)
                  Layout.alignment: Qt.AlignVCenter
                  radius: height / 2
                  color: root.track
                  clip: true

                  Rectangle {
                    height: parent.height
                    radius: parent.radius
                    width: parent.width * (root.corePercent[index] / 100) * root.cpuReveal
                    color: root.cardText

                    Behavior on width {
                      enabled: root.cpuReveal >= 1
                      NumberAnimation {
                        duration: Style.duration(220)
                        easing.type: Easing.OutCubic
                      }
                    }
                  }
                }

                Text {
                  Layout.preferredWidth: Style.space(20)
                  textFormat: Text.PlainText
                  text: Commons.I18n.formatNumber(root.corePercent[index], 0)
                  color: root.cardMuted
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall - 2
                  horizontalAlignment: Text.AlignRight
                  renderType: Text.NativeRendering
                }
              }
            }
          }
        }

        // ---- Memory -------------------------------------------------------

        Column {
          width: parent.width
          visible: root.showMemory
          spacing: Style.space(6)

          Item {
            width: parent.width
            implicitHeight: Math.max(memoryLabel.implicitHeight, memoryValue.implicitHeight)

            Row {
              id: memoryLabel
              spacing: Style.space(6)

              Text {
                textFormat: Text.PlainText
                text: "\uf233"
                color: root.cardText
                font.family: root.fontFamily
                font.pixelSize: Style.bar.iconFont
                renderType: Text.NativeRendering
              }

              Text {
                textFormat: Text.PlainText
                text: strings.t("memory.label")
                color: root.cardMuted
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                renderType: Text.NativeRendering
              }
            }

            Text {
              id: memoryValue
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.byteText(root.memory.used) + " / " + root.byteText(root.memory.total)
              color: root.cardText
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              renderType: Text.NativeRendering
            }
          }

          Rectangle {
            width: parent.width
            height: Style.space(5)
            radius: height / 2
            color: root.track
            clip: true

            Rectangle {
              height: parent.height
              width: parent.width * root.memoryUsedRatio * root.memoryReveal
              color: root.cardText

              Behavior on width {
                enabled: root.memoryReveal >= 1
                NumberAnimation {
                  duration: Style.duration(220)
                  easing.type: Easing.OutCubic
                }
              }
            }

            Rectangle {
              height: parent.height
              x: parent.width * root.memoryUsedRatio * root.memoryReveal
              width: parent.width * root.memoryCachedRatio * root.memoryReveal
              color: Util.alpha(root.cardText, 0.22)
            }
          }

          Row {
            spacing: Style.space(12)

            Row {
              spacing: Style.space(4)

              Rectangle {
                width: 5
                height: 5
                radius: 1.5
                color: root.cardText
                y: Math.round((parent.height - height) / 2)
              }

              Text {
                textFormat: Text.PlainText
                text: strings.t("memory.used") + " " + root.byteText(root.memory.used)
                color: root.cardMuted
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall - 2
                renderType: Text.NativeRendering
              }
            }

            Row {
              spacing: Style.space(4)

              Rectangle {
                width: 5
                height: 5
                radius: 1.5
                color: Util.alpha(root.cardText, 0.22)
                y: Math.round((parent.height - height) / 2)
              }

              Text {
                textFormat: Text.PlainText
                text: strings.t("memory.cached") + " " + root.byteText(root.memory.cached)
                color: root.cardMuted
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall - 2
                renderType: Text.NativeRendering
              }
            }

            Row {
              spacing: Style.space(4)

              Rectangle {
                width: 5
                height: 5
                radius: 1.5
                color: root.track
                y: Math.round((parent.height - height) / 2)
              }

              Text {
                textFormat: Text.PlainText
                text: strings.t("memory.free") + " " + root.byteText(root.memory.free)
                color: root.cardMuted
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall - 2
                renderType: Text.NativeRendering
              }
            }
          }
        }

        // ---- Disk ---------------------------------------------------------

        Column {
          width: parent.width
          visible: root.showDisk && root.rootDisk !== null
          spacing: Style.space(6)

          Item {
            width: parent.width
            implicitHeight: Math.max(diskLabel.implicitHeight, diskValue.implicitHeight)

            Row {
              id: diskLabel
              spacing: Style.space(6)

              Text {
                textFormat: Text.PlainText
                text: "\uf0a0"
                color: root.cardText
                font.family: root.fontFamily
                font.pixelSize: Style.bar.iconFont
                renderType: Text.NativeRendering
              }

              Text {
                textFormat: Text.PlainText
                text: strings.t("disk.label")
                color: root.cardMuted
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                renderType: Text.NativeRendering
              }
            }

            Text {
              id: diskValue
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.rootDisk
                ? root.percentText(root.rootDisk.percent) + " · "
                  + root.byteText(root.rootDisk.used) + " / " + root.byteText(root.rootDisk.total)
                : "--"
              color: root.cardText
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              renderType: Text.NativeRendering
            }
          }

          Rectangle {
            width: parent.width
            height: Style.space(5)
            radius: height / 2
            color: root.track
            clip: true

            Rectangle {
              height: parent.height
              width: parent.width * (root.diskPercent / 100) * root.diskReveal
              color: root.cardText

              Behavior on width {
                enabled: root.diskReveal >= 1
                NumberAnimation {
                  duration: Style.duration(220)
                  easing.type: Easing.OutCubic
                }
              }
            }
          }

          Row {
            width: parent.width
            spacing: Style.space(14)

            Repeater {
              model: Math.min(2, root.disks.length)

              Text {
                textFormat: Text.PlainText
                text: root.disks[index]
                  ? root.disks[index].mount + " " + root.byteText(root.disks[index].used)
                    + " / " + root.byteText(root.disks[index].total)
                  : ""
                color: root.cardMuted
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall - 2
                renderType: Text.NativeRendering
              }
            }
          }
        }
      }
    }
  }
}
