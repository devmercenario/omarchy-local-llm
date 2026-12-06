import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// Local LLM dropdown: one row per configured model with its engine icon,
// click or press Enter to start or stop. Only one server runs at a time, so
// activating another entry stops whichever local LLM is currently running.
Panel {
  id: root
  moduleName: "devmercenario.local-llm"
  ipcTarget: "devmercenario.local-llm"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  property string helper: ""

  readonly property string pluginDir: Qt.resolvedUrl(".").toString()
    .replace(/^file:\/\//, "").replace(/\/$/, "")

  property var models: []
  property string configPath: ""
  property string configSource: ""
  property string userConfig: ""
  property string runState: "stopped"
  property string currentId: ""
  property string activeEngineName: ""
  property bool loaded: false
  property bool busy: false
  property int cursor: 0

  readonly property color contentFg: bar ? bar.foreground : Color.foreground
  readonly property string contentFont: bar ? bar.fontFamily : Style.font.family
  readonly property int rowHeight: Style.space(46)
  readonly property int iconSize: Style.space(18)
  readonly property int hairline: Math.max(1, Style.space(1))

  function open() {
    refresh()
    root.controller.show()
  }

  function close() {
    root.controller.hide()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.hostWidget || root, direction)
    return false
  }

  function resolveIconSource(iconName) {
    var name = String(iconName || "").trim()
    if (name === "") return root.pluginDir + "/assets/generic.svg"
    if (name.indexOf("file://") === 0 || name.indexOf("/") === 0)
      return name
    if (name.indexOf(".svg") === name.length - 4 && name.length > 4)
      return root.pluginDir + "/assets/" + name
    if (name === "llama" || name === "basalt" || name === "strata" || name === "generic")
      return root.pluginDir + "/assets/" + name + ".svg"
    return root.pluginDir + "/assets/generic.svg"
  }

  function refresh() {
    if (helper === "" || listProc.running) return
    listProc.running = true
  }

  function applyList(output) {
    try {
      var s = JSON.parse(String(output || "").trim())
      models = s.models || []
      configPath = s.config || ""
      configSource = s.configSource || ""
      userConfig = s.userConfig || ""
      runState = s.state || "stopped"
      currentId = s.current || ""
      activeEngineName = s.activeEngineName || ""
    } catch (e) {
      models = []
    }
    loaded = true
    busy = false
    if (cursor >= models.length) cursor = 0
  }

  function activate(id) {
    if (busy || helper === "") return
    busy = true
    actionProc.command = [helper, "toggle", id]
    actionProc.running = true
  }

  function moveCursor(dy) {
    if (models.length === 0) return
    cursor = (cursor + dy + models.length) % models.length
  }

  function activateCursor() {
    if (cursor >= 0 && cursor < models.length) activate(models[cursor].id)
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.hostWidget || root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(content.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onActivateRequested: root.activateCursor()
      onMoveRequested: function (dx, dy) { root.moveCursor(dy) }
      onTabRequested: function (direction) { root.switchPanel(direction) }
      onTextKey: function (t) { if (t === "r") root.refresh() }

      Column {
        id: content
        width: parent.width
        spacing: Style.spacing.lg

        // --- header: title and live engine status --------------------------
        Item {
          width: parent.width
          height: title.implicitHeight

          Text {
            id: title
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "Local LLM"
            color: root.contentFg
            font.family: root.contentFont
            font.pixelSize: Style.font.title
            font.bold: true
          }

          Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.runState !== "stopped"
            text: (root.activeEngineName !== "" ? root.activeEngineName + " · " : "")
              + (root.runState === "starting" ? "starting…" : "running")
            color: Util.alpha(root.contentFg, root.runState === "running" ? 0.9 : 0.6)
            font.family: root.contentFont
            font.pixelSize: Style.font.caption
          }
        }

        Rectangle {
          width: parent.width
          height: root.hairline
          color: Util.alpha(root.contentFg, 0.12)
        }

        Text {
          visible: root.loaded && root.models.length === 0
          width: parent.width
          text: "No models configured."
          color: Util.alpha(root.contentFg, 0.7)
          font.family: root.contentFont
          font.pixelSize: Style.font.body
        }

        // --- models, one per row, divided by hairlines ---------------------
        Column {
          width: parent.width
          spacing: 0

          Repeater {
            model: root.models

            delegate: Rectangle {
              required property var modelData
              required property int index

              width: content.width
              height: root.rowHeight
              color: "transparent"

              Row {
                anchors.fill: parent
                spacing: Style.spacing.md

                Item {
                  width: root.iconSize
                  height: root.iconSize
                  anchors.verticalCenter: parent.verticalCenter

                  Image {
                    id: rowIconImage
                    anchors.fill: parent
                    source: root.resolveIconSource(modelData.icon)
                    sourceSize.width: 48
                    sourceSize.height: 48
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    visible: false
                    layer.enabled: true
                  }

                  Rectangle {
                    anchors.fill: rowIconImage
                    color: modelData.failed ? Color.urgent : root.contentFg
                    opacity: modelData.failed ? 1.0
                      : modelData.state === "running" ? 1.0
                      : (modelData.state === "starting" ? 0.7 : 0.45)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                      maskEnabled: true
                      maskSource: rowIconImage
                      maskThresholdMin: 0.5
                      maskSpreadAtMin: 1.0
                    }
                  }
                }

                Column {
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.spacing.xxs
                  width: parent.width - root.iconSize - modelToggle.width - Style.spacing.md * 2

                  Text {
                    width: parent.width
                    text: modelData.name
                    color: (modelData.active || index === root.cursor)
                      ? root.contentFg
                      : Util.alpha(root.contentFg, 0.88)
                    font.family: root.contentFont
                    font.pixelSize: Style.font.body
                    font.bold: modelData.active
                    elide: Text.ElideRight
                  }

                  Text {
                    width: parent.width
                    text: (modelData.failed && modelData.error !== "")
                      ? modelData.error
                      : ((modelData.engineName || modelData.engine || "custom")
                        + (modelData.port > 0 ? " · :" + modelData.port : ""))
                    color: modelData.failed
                      ? Util.alpha(Color.urgent, 0.9)
                      : Util.alpha(root.contentFg, 0.5)
                    font.family: root.contentFont
                    font.pixelSize: Style.font.caption
                    elide: Text.ElideRight
                  }
                }

                ToggleSwitch {
                  id: modelToggle
                  anchors.verticalCenter: parent.verticalCenter
                  checked: modelData.active
                  busy: root.busy
                  interactive: false
                  foreground: root.contentFg
                  accent: Color.accent
                }
              }

              Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: root.hairline
                visible: index < root.models.length - 1
                color: Util.alpha(root.contentFg, 0.12)
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.activate(modelData.id)
                onEntered: root.cursor = index
              }
            }
          }
        }

        // --- footer: config location ---------------------------------------
        Rectangle {
          width: parent.width
          height: root.hairline
          color: Util.alpha(root.contentFg, 0.12)
        }

        Text {
          width: parent.width
          text: root.configSource === "bundled"
            ? "Using bundled defaults — run: omarchy-local-llm init"
            : "config · " + root.configPath
          color: Util.alpha(root.contentFg, 0.45)
          font.family: root.contentFont
          font.pixelSize: Style.font.caption
          wrapMode: Text.Wrap
        }
      }
    }
  }

  Timer {
    interval: 1500
    running: root.opened
    repeat: true
    onTriggered: root.refresh()
  }

  Process {
    id: listProc
    command: [root.helper, "list", "--json"]

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyList(text)
    }
  }

  Process {
    id: actionProc
    onExited: function (code) {
      root.refresh()
      if (root.hostWidget && typeof root.hostWidget.refreshStatus === "function")
        root.hostWidget.refreshStatus()
    }
  }
}
