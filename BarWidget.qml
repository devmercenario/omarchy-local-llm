import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// Local LLM bar widget.
//
// Left click opens the multi-engine dropdown (llama.cpp, Basalt, Strata, or
// custom tools); right click opens the active server's Web UI in the browser.
// The bar icon switches dynamically to the active tool's icon at full opacity
// while running and stays dimmed at idleOpacity when stopped.
BarWidget {
  id: root
  moduleName: "devmercenario.local-llm"

  readonly property string pluginDir: Qt.resolvedUrl(".").toString()
    .replace(/^file:\/\//, "").replace(/\/$/, "")
  readonly property string helper: pluginDir + "/bin/omarchy-local-llm"

  readonly property int refreshMs: Math.max(2, Number(root.setting("refreshIntervalSec", 4))) * 1000
  readonly property real idleOpacity: Number(root.setting("idleOpacity", 0.35))
  readonly property string defaultIcon: String(root.setting("defaultIcon", "generic") || "generic")
  readonly property string glyph: root.setting("glyph", "")

  property string serverState: "stopped"
  property string modelId: ""
  property string modelName: ""
  property string engineId: ""
  property string engineName: ""
  property string activeIcon: ""
  property string serverUrl: ""
  property bool busy: false

  // Panel lifecycle contract expected by the bar (findPanelWidget looks for
  // open/close/opened on the widget root).
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function open() {
    if (panelLoader.item) panelLoader.item.open()
  }

  function close() {
    if (panelLoader.item) panelLoader.item.close()
  }

  function toggle() {
    if (panelLoader.item) panelLoader.item.toggle()
  }

  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  function injectPanel() {
    if (!panelLoader.item) return
    panelLoader.item.bar = root.bar
    panelLoader.item.anchorItem = button
    panelLoader.item.hostWidget = root
    panelLoader.item.helper = root.helper
  }

  function resolveIconSource(iconName) {
    var name = String(iconName || "").trim()
    if (name === "") name = root.defaultIcon || "generic"
    if (name.indexOf("file://") === 0 || name.indexOf("/") === 0)
      return name
    if (name.indexOf(".svg") === name.length - 4 && name.length > 4)
      return root.pluginDir + "/assets/" + name
    if (name === "llama" || name === "basalt" || name === "strata" || name === "generic")
      return root.pluginDir + "/assets/" + name + ".svg"
    return root.pluginDir + "/assets/generic.svg"
  }

  function refreshStatus() {
    if (!statusProc.running) statusProc.running = true
  }

  function applyStatus(output) {
    try {
      var s = JSON.parse(String(output || "").trim())
      serverState = s.state || "stopped"
      modelId = s.id || ""
      modelName = s.name || s.id || ""
      engineId = s.engine || ""
      engineName = s.engineName || s.engine || ""
      activeIcon = s.icon || ""
      serverUrl = s.url || ""
    } catch (e) {
      serverState = "stopped"
      modelId = ""
      modelName = ""
      engineId = ""
      engineName = ""
      activeIcon = ""
      serverUrl = ""
    }
    busy = false
  }

  function tooltip() {
    var prefix = engineName !== "" ? engineName : "Local LLM"
    if (serverState === "running")
      return prefix + " · " + (modelName || modelId) + (serverUrl ? " — " + serverUrl : "")
    if (serverState === "starting")
      return prefix + " · starting " + (modelName || modelId)
    return "Local LLM: stopped"
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()

  Timer {
    interval: root.refreshMs
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refreshStatus()
  }

  Process {
    id: statusProc
    command: [root.helper, "status", "--json"]

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyStatus(text)
    }

    onExited: function (exitCode) {
      root.busy = false
    }
  }

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  IpcHandler {
    target: "devmercenario.local-llm"

    function refresh(): void {
      root.refreshStatus()
    }

    function open(): void {
      root.open()
    }

    function close(): void {
      root.close()
    }

    function toggle(): void {
      root.toggle()
    }
  }

  Component {
    id: engineIcon

    Item {
      Image {
        id: engineIconImage
        anchors.fill: parent
        source: root.resolveIconSource(root.serverState !== "stopped" ? root.activeIcon : "")
        sourceSize.width: 64
        sourceSize.height: 64
        fillMode: Image.PreserveAspectFit
        smooth: true
        visible: false
        layer.enabled: true
      }

      Rectangle {
        anchors.fill: engineIconImage
        color: button.active && button.useActiveColor ? button.activeColor : button.foreground
        layer.enabled: true
        layer.effect: MultiEffect {
          maskEnabled: true
          maskSource: engineIconImage
          maskThresholdMin: 0.5
          maskSpreadAtMin: 1.0
        }
      }
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.glyph
    iconComponent: root.glyph === "" ? engineIcon : null
    opacity: root.busy ? 0.6
      : (root.serverState === "running" ? 1.0
        : (root.serverState === "starting" ? 0.75 : root.idleOpacity))
    tooltipText: root.tooltip()

    onPressed: function (buttonCode) {
      if (buttonCode === Qt.RightButton && root.serverUrl !== "" && root.bar)
        root.bar.run("xdg-open " + root.bar.shellQuote(root.serverUrl))
      else
        root.toggle()
    }
  }
}
