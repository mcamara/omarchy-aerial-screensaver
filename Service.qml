import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Read and change the Aerial state with the `aerial` command in bin/.
// Each call gives an argv array. Thus no value goes through a shell.
Item {
  id: root

  // The panel sets this to true while it is open.
  property bool active: false

  // Use the command in this plugin folder. Thus the plugin does not need `aerial` on PATH.
  readonly property string aerialPath: String(Qt.resolvedUrl("bin/aerial")).replace(/^file:\/\//, "")

  property bool loaded: false
  property string quality: "4k"
  property bool enabled: false
  property int idleSeconds: 150
  property var videos: []
  property bool downloading: false
  property var progress: null
  property real diskBytes: 0
  property string error: ""

  readonly property int onDiskCount: countWhere(function (v) { return v.onDisk })
  readonly property int pickedCount: countWhere(function (v) { return v.picked })
  readonly property int queuedCount: countWhere(function (v) { return v.picked && !v.onDisk })
  readonly property int progressPercent: progress && progress.total > 0
    ? Math.min(100, Math.floor(progress.have * 100 / progress.total)) : 0

  signal stateLoaded()

  function countWhere(test) {
    var n = 0
    for (var i = 0; i < videos.length; i++) if (test(videos[i])) n++
    return n
  }

  function refresh() {
    if (!stateProc.running) stateProc.running = true
  }

  function apply(nextQuality, shots) {
    root.downloading = true
    applyProc.command = [root.aerialPath, "apply", nextQuality].concat(shots)
    applyProc.running = true
  }

  function prune() {
    applyProc.command = [root.aerialPath, "prune"]
    applyProc.running = true
  }

  function preview() {
    Quickshell.execDetached([root.aerialPath, "preview"])
  }

  function setEnabled(on) {
    root.enabled = on
    applyProc.command = [root.aerialPath, on ? "enable" : "disable"]
    applyProc.running = true
  }

  function parse(raw) {
    var state
    try { state = JSON.parse(String(raw || "")) } catch (e) {
      root.error = "The aerial command did not return JSON."
      return
    }
    if (!state || !Array.isArray(state.videos)) return

    root.quality = state.quality === "1080p" ? "1080p" : "4k"
    root.enabled = state.enabled === true
    root.idleSeconds = Math.max(0, Math.floor(Number(state.idleSeconds) || 0))
    root.videos = state.videos.slice(0, 500).map(function (v) {
      return {
        shot: String(v.shot || "").slice(0, 64),
        name: String(v.name || "").slice(0, 80),
        category: String(v.category || "").slice(0, 40),
        description: String(v.description || "").slice(0, 120),
        picked: v.picked === true,
        onDisk: v.onDisk === true
      }
    })
    root.downloading = state.downloading === true
    root.progress = state.progress && typeof state.progress === "object" ? {
      shot: String(state.progress.shot || ""),
      name: String(state.progress.name || "").slice(0, 80),
      total: Number(state.progress.total) || 0,
      have: Number(state.progress.have) || 0
    } : null
    root.diskBytes = Number(state.diskBytes) || 0
    root.error = String(state.error || "").slice(0, 200)
    root.loaded = true
    root.stateLoaded()
  }

  Process {
    id: stateProc
    command: [root.aerialPath, "state"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.parse(text)
    }
  }

  Process {
    id: applyProc
    onExited: refreshSoon.restart()
  }

  Timer {
    id: refreshSoon
    interval: 500
    onTriggered: root.refresh()
  }

  // Read the state every 1.5 s while the panel is open, and every 5 s during a download.
  // At other times, read it every 30 s. Thus a change from the `aerial` command gets to the idle monitor.
  Timer {
    interval: root.active ? 1500 : root.downloading ? 5000 : 30000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  // While Aerial is enabled, the Omarchy idle service starts no screensaver.
  // Thus this monitor starts Aerial after the same idle.screensaver timeout.
  // `aerial launch` does not start Aerial when the session is locked or when Stay Awake is on.
  IdleMonitor {
    enabled: root.loaded && root.enabled && root.idleSeconds > 0
    timeout: Math.max(1, root.idleSeconds)
    respectInhibitors: true
    onIsIdleChanged: {
      console.log("aerial idle", isIdle, "timeout", timeout)
      if (isIdle) Quickshell.execDetached([root.aerialPath, "launch"])
    }
  }

  Component.onCompleted: refresh()
}
