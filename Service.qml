import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Start Aerial when the computer is idle, and lock the session on time while Aerial plays.
// The shell makes one copy of this service, for all monitors. The bar can have one widget on each monitor.
//
// While Aerial is enabled, the Omarchy idle service starts no screensaver.
// Thus this service starts Aerial after the same idle.screensaver timeout.
// `aerial launch` makes the decision: it knows if Aerial is enabled and if the session is locked.
Item {
  id: root

  readonly property string aerialPath: String(Qt.resolvedUrl("bin/aerial")).replace(/^file:\/\//, "")
  readonly property int defaultIdleSeconds: 150
  readonly property int defaultLockSeconds: 300

  // `aerial launch` returns this code when an app or Stay Awake keeps the screen on.
  readonly property int blockedExitCode: 75

  // 0 means that the user turned the idle screensaver or the idle lock off.
  property int idleSeconds: defaultIdleSeconds
  property int lockSeconds: defaultLockSeconds

  function secondsFrom(value, fallback) {
    return typeof value === "number" && isFinite(value) && value >= 0 ? Math.floor(value) : fallback
  }

  function readConfig(raw) {
    var config
    // The shell can write this file at the same time. Keep the last values until the file is complete.
    try { config = JSON.parse(String(raw || "")) } catch (e) { return }
    var idle = config && config.idle ? config.idle : {}
    root.idleSeconds = secondsFrom(idle.screensaver, root.defaultIdleSeconds)
    root.lockSeconds = secondsFrom(idle.lock, root.defaultLockSeconds)
  }

  function launch() {
    if (!launchProc.running) launchProc.running = true
  }

  // An IdleMonitor with a new timeout can stop its reports. Turn the monitor off and on to prevent this.
  // The Omarchy idle service does the same.
  onIdleSecondsChanged: rearmTimer.restart()
  onLockSecondsChanged: rearmTimer.restart()

  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onLoaded: root.readConfig(text())
    onFileChanged: reload()
  }

  IdleMonitor {
    id: idleMonitor
    enabled: root.idleSeconds > 0 && !rearmTimer.running
    timeout: Math.max(1, root.idleSeconds)
    respectInhibitors: true
    onIsIdleChanged: {
      if (isIdle) root.launch()
      else retryTimer.stop()
    }
  }

  // Hyprland starts the idle time again when a window opens, and each Aerial player is a window.
  // Thus the Omarchy idle service locks the session too late while Aerial plays.
  // A monitor that ignores inhibitors does not have this problem.
  // `aerial lock-if-playing` makes sure that Aerial plays, and that no app and no Stay Awake prevents the lock.
  IdleMonitor {
    enabled: root.lockSeconds > 0 && !rearmTimer.running
    timeout: Math.max(1, root.lockSeconds)
    respectInhibitors: false
    onIsIdleChanged: if (isIdle) Quickshell.execDetached([root.aerialPath, "lock-if-playing"])
  }

  Timer {
    id: rearmTimer
    interval: 150
  }

  Process {
    id: launchProc
    command: [root.aerialPath, "launch"]
    onExited: function (exitCode) {
      if (exitCode === root.blockedExitCode && idleMonitor.isIdle) retryTimer.restart()
    }
  }

  // An app can stop its block while the computer is still idle, for example when a video ends.
  Timer {
    id: retryTimer
    interval: 15000
    onTriggered: if (idleMonitor.isIdle) root.launch()
  }
}
