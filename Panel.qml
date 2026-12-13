import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "mcamara.aerial-screensaver"
  ipcTarget: "aerial-screensaver"

  readonly property string glyph: "󱄄"
  readonly property string checkGlyph: "󰄬"
  readonly property var categories: ["All", "Landscapes", "Cities", "Space", "Underwater", "Installed"]

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // The picks and the quality in the panel. They can be different from the saved state until you click Apply.
  property string localQuality: "4k"
  property var localPicked: ({})
  property bool applying: false
  property bool localLoaded: false
  property bool pruneArmed: false
  property string filter: "All"

  property int cursorIndex: 0
  property bool cursorActive: false

  readonly property var shownVideos: aerial.videos.filter(function (v) {
    if (root.filter === "Installed") return v.onDisk
    return root.filter === "All" || v.category === root.filter
  })

  readonly property bool qualityChanged: localQuality !== aerial.quality
  readonly property int downloadCount: aerial.videos.filter(function (v) {
    return root.localPicked[v.shot] === true && (!v.onDisk || root.qualityChanged)
  }).length
  readonly property int removeCount: aerial.videos.filter(function (v) {
    return root.localPicked[v.shot] !== true && v.onDisk
  }).length
  readonly property int localPickedCount: aerial.videos.filter(function (v) {
    return root.localPicked[v.shot] === true
  }).length
  readonly property bool dirty: {
    if (!aerial.loaded || !localLoaded || applying) return false
    if (qualityChanged) return true
    for (var i = 0; i < aerial.videos.length; i++) {
      var v = aerial.videos[i]
      if ((root.localPicked[v.shot] === true) !== v.picked) return true
    }
    return false
  }

  readonly property string heroMeta: {
    if (aerial.error !== "") return aerial.error
    if (!aerial.loaded) return strings.t("hero.loading")
    if (aerial.downloading && aerial.progress)
      return strings.t("hero.downloading").arg(aerial.progress.name).arg(aerial.progressPercent)
        + " · " + strings.tn("hero.queued", aerial.queuedCount).arg(Commons.I18n.formatNumber(aerial.queuedCount))
    if (!aerial.enabled) return strings.t("hero.disabled")
    if (aerial.onDiskCount === 0) return strings.t("hero.empty")
    return strings.tn("hero.ready", aerial.onDiskCount)
      .arg(Commons.I18n.formatNumber(aerial.onDiskCount))
      .arg(Commons.I18n.formatNumber(aerial.diskBytes / 1073741824, 1))
  }

  readonly property var cursorRows: {
    var rows = ["enable", "quality", "filter"]
    for (var i = 0; i < shownVideos.length; i++) rows.push("video:" + shownVideos[i].shot)
    if (dirty) rows.push("apply", "revert")
    if (aerial.onDiskCount > 0) rows.push("preview")
    rows.push("prune")
    return rows
  }
  readonly property string cursorRow: cursorRows.length === 0
    ? "" : cursorRows[Math.max(0, Math.min(cursorIndex, cursorRows.length - 1))]

  function rowHasCursor(name) { return cursorActive && cursorRow === name }

  function focusRow(name) {
    var at = cursorRows.indexOf(name)
    if (at < 0) return
    cursorActive = true
    cursorIndex = at
  }

  function moveCursor(dy) {
    cursorActive = true
    cursorIndex = Math.max(0, Math.min(cursorRows.length - 1, cursorIndex + dy))
    Qt.callLater(scrollToCursor)
  }

  function nudgeCursor(dx) {
    if (cursorRow === "quality") localQuality = localQuality === "4k" ? "1080p" : "4k"
    else if (cursorRow === "filter") cycleFilter(dx)
  }

  function cycleFilter(dx) {
    var at = categories.indexOf(filter)
    filter = categories[(at + dx + categories.length) % categories.length]
  }

  function activateCursor() {
    var name = cursorRow
    if (name.indexOf("video:") === 0) togglePick(name.substring(6))
    else if (name === "enable") aerial.setEnabled(!aerial.enabled)
    else if (name === "quality") nudgeCursor(1)
    else if (name === "filter") cycleFilter(1)
    else if (name === "apply") applyChanges()
    else if (name === "revert") resetLocal()
    else if (name === "preview") root.preview()
    else if (name === "prune") prune()
  }

  function scrollToCursor() {
    var item = null
    var name = cursorRow
    if (name.indexOf("video:") === 0) {
      for (var i = 0; i < videoRepeater.count; i++) {
        var row = videoRepeater.itemAt(i)
        if (row && row.rowName === name) { item = row; break }
      }
    } else if (name === "filter") {
      item = filterGroup
    } else if (name === "quality" || name === "enable") {
      panelFlick.contentY = 0
      return
    } else {
      return
    }
    if (!item) return
    var y = item.mapToItem(column, 0, 0).y
    if (y < panelFlick.contentY) panelFlick.contentY = y
    else if (y + item.height > panelFlick.contentY + panelFlick.height)
      panelFlick.contentY = Math.min(column.implicitHeight - panelFlick.height, y + item.height - panelFlick.height)
  }

  function togglePick(shot) {
    var next = Object.assign({}, localPicked)
    if (next[shot] === true) delete next[shot]
    else next[shot] = true
    localPicked = next
  }

  function resetLocal() {
    var next = {}
    for (var i = 0; i < aerial.videos.length; i++)
      if (aerial.videos[i].picked) next[aerial.videos[i].shot] = true
    localPicked = next
    localQuality = aerial.quality
    localLoaded = aerial.loaded
  }

  function applyChanges() {
    if (!dirty) return
    var shots = []
    for (var i = 0; i < aerial.videos.length; i++)
      if (localPicked[aerial.videos[i].shot] === true) shots.push(aerial.videos[i].shot)
    applying = true
    aerial.apply(localQuality, shots)
  }

  // Close the panel first. Thus the screensaver gets the keyboard focus.
  function preview() {
    root.close()
    aerial.preview()
  }

  function prune() {
    if (!pruneArmed) {
      pruneArmed = true
      pruneTimer.restart()
      return
    }
    pruneArmed = false
    pruneTimer.stop()
    localPicked = ({})
    applying = true
    aerial.prune()
  }

  Timer {
    id: pruneTimer
    interval: 4000
    onTriggered: root.pruneArmed = false
  }

  function videoState(v) {
    var picked = localPicked[v.shot] === true
    if (!picked) return v.onDisk ? strings.t("state.toRemove") : ""
    if (aerial.downloading && aerial.progress && aerial.progress.shot === v.shot)
      return strings.t("state.downloading").arg(aerial.progressPercent)
    if (v.onDisk && !qualityChanged) return strings.t("state.onDisk")
    if (v.picked && aerial.downloading) return strings.t("state.queued")
    return strings.t("state.toDownload")
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: if (!opened) pruneArmed = false
  else {
    cursorActive = false
    cursorIndex = 0
    if (panelFlick) panelFlick.contentY = 0
    if (!dirty) resetLocal()
    aerial.refresh()
    Qt.callLater(function () { keyCatcher.forceActiveFocus() })
  }

  // Omarchy 4.6 closes only its own screensaver when the session locks. Thus Aerial must close itself.
  // Omarchy 4.5 does not have this property. There, the lock screen closes Aerial.
  readonly property bool sessionLocked: !!bar && bar.sessionLocked === true
  onSessionLockedChanged: if (sessionLocked) aerial.stop()

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  AerialState {
    id: aerial
    active: root.opened
    onStateLoaded: {
      if (root.applying) root.applying = false
      if (!root.localLoaded || !root.dirty) root.resetLocal()
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.glyph
    onPressed: function (buttonCode) {
      if (buttonCode === Qt.RightButton) root.preview()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    // Make the panel wider when the filter row needs more space, as in German or Dutch.
    contentWidth: panel.fittedContentWidth(Math.max(Style.space(520), filterGroup.implicitWidth + Style.space(4)))
    contentHeight: panel.fittedContentHeight(column.implicitHeight + footer.implicitHeight + Style.space(8), Style.space(640))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function (dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        if (dy !== 0) root.moveCursor(dy)
        else if (dx !== 0) root.nudgeCursor(dx)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function (direction) { root.switchPanel(direction) }
      onTextKey: function (t) {
        var key = String(t).toLowerCase()
        if (key === "a") root.applyChanges()
        else if (key === "p") root.preview()
        else if (key === "r") aerial.refresh()
        else if (key === "u") root.resetLocal()
        else if (key === "e") aerial.setEnabled(!aerial.enabled)
      }

      Flickable {
        id: panelFlick
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footer.top
        anchors.bottomMargin: Style.space(8)
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(12)

          PanelHero {
            id: hero
            width: parent.width
            title: strings.t("title")
            meta: root.heroMeta
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconOpacity: aerial.enabled ? 1.0 : 0.5
            trailingControl: Component {
              ToggleSwitch {
                id: enableSwitch
                checked: aerial.enabled
                hasCursor: root.rowHasCursor("enable")
                foreground: root.foreground
                onHovered: function (on) { if (on) root.focusRow("enable") }
                onToggled: aerial.setEnabled(!aerial.enabled)

                PanelToolTip {
                  visible: enableSwitch.containsMouse
                  text: aerial.enabled ? strings.t("enable.on") : strings.t("enable.off")
                  fontFamily: root.fontFamily
                }
              }
            }
            iconComponent: Component {
              Text {
                textFormat: Text.PlainText
                text: root.glyph
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.displayLarge
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(8)

            PanelSectionHeader {
              text: strings.t("section.quality")
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            ButtonGroup {
              options: [{ value: "4k", label: "4K" }, { value: "1080p", label: "1080p" }]
              value: root.localQuality
              foreground: root.foreground
              fontFamily: root.fontFamily
              focusable: false
              cursorIndex: root.rowHasCursor("quality") ? (root.localQuality === "4k" ? 0 : 1) : -1
              onChanged: function (v) { root.localQuality = v }
              onHovered: function (index, isHovered) { if (isHovered) root.focusRow("quality") }
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              text: strings.t("quality." + root.localQuality)
                + (root.qualityChanged ? " " + strings.t("quality.changed") : "")
              color: root.qualityChanged ? root.urgent : root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
          }

          PanelSeparator { foreground: root.foreground }

          Column {
            width: parent.width
            spacing: Style.space(8)

            PanelSectionHeader {
              text: strings.t("section.videos") + " · "
                + strings.tn("videos.picked", root.localPickedCount).arg(Commons.I18n.formatNumber(root.localPickedCount)).toUpperCase()
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            ButtonGroup {
              id: filterGroup
              options: root.categories.map(function (c) { return { value: c, label: strings.t("filter." + c) } })
              value: root.filter
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              focusable: false
              cursorIndex: root.rowHasCursor("filter") ? root.categories.indexOf(root.filter) : -1
              onChanged: function (v) { root.filter = v }
              onHovered: function (index, isHovered) { if (isHovered) root.focusRow("filter") }
            }

            Column {
              width: parent.width
              spacing: Style.space(2)

              Repeater {
                id: videoRepeater
                model: root.shownVideos
                VideoRow {
                  required property var modelData
                  width: parent.width
                  video: modelData
                }
              }
            }
          }

        }
      }

      Column {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        spacing: Style.space(8)

        PanelSeparator { foreground: root.foreground }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          text: root.pruneArmed
            ? strings.t("action.pruneConfirm").arg(Commons.I18n.formatNumber(aerial.diskBytes / 1073741824, 1))
            : root.dirty
              ? strings.t("action.applySummary").arg(root.downloadCount).arg(root.removeCount)
              : strings.t("hint.keys")
          color: root.pruneArmed ? root.urgent : root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }

        RowLayout {
          id: footerButtons
          // All four buttons get the same width.
          readonly property real buttonWidth: (width - spacing * 3) / 4
          width: parent.width
          spacing: Style.space(8)

          Button {
            Layout.preferredWidth: footerButtons.buttonWidth
            enabled: root.dirty
            text: strings.t("action.apply")
            iconText: "󰇚"
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            foreground: root.foreground
            bordered: root.dirty
            hasCursor: root.rowHasCursor("apply")
            onClicked: root.applyChanges()
            onHovered: function (isHovered) { if (isHovered) root.focusRow("apply") }
          }

          Button {
            Layout.preferredWidth: footerButtons.buttonWidth
            enabled: root.dirty
            text: strings.t("action.revert")
            iconText: "󰕌"
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            foreground: root.foreground
            hasCursor: root.rowHasCursor("revert")
            onClicked: root.resetLocal()
            onHovered: function (isHovered) { if (isHovered) root.focusRow("revert") }
          }

          Button {
            Layout.preferredWidth: footerButtons.buttonWidth
            enabled: aerial.onDiskCount > 0
            text: strings.t("action.preview")
            iconText: "󰐊"
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            foreground: root.foreground
            hasCursor: root.rowHasCursor("preview")
            onClicked: root.preview()
            onHovered: function (isHovered) { if (isHovered) root.focusRow("preview") }
          }

          Button {
            Layout.preferredWidth: footerButtons.buttonWidth
            enabled: aerial.diskBytes > 0 || aerial.pickedCount > 0
            text: root.pruneArmed ? strings.t("action.pruneSure") : strings.t("action.prune")
            iconText: "󰆴"
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            foreground: root.pruneArmed ? root.urgent : root.foreground
            accent: root.urgent
            bordered: root.pruneArmed
            hasCursor: root.rowHasCursor("prune")
            onClicked: root.prune()
            onHovered: function (isHovered) { if (isHovered) root.focusRow("prune") }
          }
        }
      }
    }
  }

  component VideoRow: CursorSurface {
    id: videoRow
    property var video: ({})
    readonly property string rowName: "video:" + video.shot
    readonly property bool picked: root.localPicked[video.shot] === true
    readonly property string stateText: root.videoState(video)

    hasCursor: root.rowHasCursor(rowName)
    foreground: root.foreground
    implicitHeight: rowContent.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: root.focusRow(videoRow.rowName)
      onClicked: root.togglePick(videoRow.video.shot)
    }

    RowLayout {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(8)

      ColumnLayout {
        id: rowContent
        Layout.fillWidth: true
        spacing: Style.space(1)

        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          text: videoRow.video.name
          color: root.foreground
          opacity: videoRow.picked ? 1.0 : 0.75
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          text: videoRow.video.description !== "" ? videoRow.video.description : videoRow.video.category
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }

      Text {
        textFormat: Text.PlainText
        Layout.alignment: Qt.AlignVCenter
        visible: videoRow.stateText !== ""
        text: videoRow.stateText
        color: videoRow.picked ? root.foreground : root.urgent
        opacity: 0.7
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }

      Text {
        textFormat: Text.PlainText
        Layout.alignment: Qt.AlignVCenter
        text: root.checkGlyph
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        opacity: videoRow.picked ? 1.0 : 0.0
      }
    }
  }
}
