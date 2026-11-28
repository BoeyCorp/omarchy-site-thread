import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import "../.."
import "../../components"
import "../../Model.js" as Model

ColumnLayout {
  id: root

  property var fleetData: ({})
  property bool isLightTheme: false

  property color foreground: (Color.foreground || "#D8DEE9")
  property color dim: (Color.dim || Qt.darker(foreground, 1.35))
  property color accent: (Color.accent || "#89B4FA")
  property color accentForeground: "#ffffff"
  property color urgent: (Color.urgent || "#FF4D5A")
  property color healthy: "#10B981"
  property color backup: "#f59e0b"
  property color cardHover: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.09)
  property color track: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.15)
  property color outline: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.18)
  property string fontFamily: Style.font.family

  property var selectedSiteIds: []
  property int chartHoverIndex: -1
  property real chartHoverMouseX: 0
  property real chartHoverMouseY: 0
  property real chartLeftPad: 38
  readonly property var activeThroughput: getActiveThroughput()

  function isSiteSelected(site) {
    if (!site) return false
    var idKey = String(site.id || "")
    var nameKey = String(site.name || "")
    var arr = root.selectedSiteIds || []
    for (var i = 0; i < arr.length; i++) {
      var item = String(arr[i])
      if ((idKey !== "" && item === idKey) || (nameKey !== "" && item === nameKey)) {
        return true
      }
    }
    return false
  }

  function toggleSiteSelection(site) {
    if (!site) return
    var key = String(site.id || site.name || "")
    if (!key) return
    var arr = (root.selectedSiteIds || []).slice()
    var foundIdx = -1
    for (var i = 0; i < arr.length; i++) {
      if (arr[i] === key || (site.name && arr[i] === site.name) || (site.id && arr[i] === site.id)) {
        foundIdx = i
        break
      }
    }
    if (foundIdx !== -1) {
      arr.splice(foundIdx, 1)
    } else {
      arr.push(key)
    }
    root.selectedSiteIds = arr
  }

  function clearSiteSelection() {
    root.selectedSiteIds = []
  }

  function getSiteThroughput(site) {
    if (typeof Model !== "undefined" && typeof Model.getSiteThroughput24h === "function") {
      return Model.getSiteThroughput24h(site)
    }
    if (site && site.wanHistory24h && site.wanHistory24h.rx && site.wanHistory24h.rx.length >= 2) {
      return { rx: site.wanHistory24h.rx, tx: site.wanHistory24h.tx || [], timestamps: site.wanHistory24h.timestamps || [], intervalMinutes: site.wanHistory24h.intervalMinutes || 5 }
    }
    return { rx: [], tx: [], timestamps: [], intervalMinutes: 5 }
  }

  function getActiveThroughput() {
    var allSites = root.fleetData && root.fleetData.sites ? root.fleetData.sites : []
    var selectedSites = []
    if (root.selectedSiteIds && root.selectedSiteIds.length > 0) {
      selectedSites = allSites.filter(function(s) {
        return root.isSiteSelected(s)
      })
    }

    var activeSites = selectedSites.length > 0 ? selectedSites : allSites
    var profiles = []
    var maxLen = 0
    var refTimestamps = []
    var refInterval = 5
    for (var s = 0; s < activeSites.length; s++) {
      var prof = getSiteThroughput(activeSites[s])
      if (prof && prof.rx && prof.rx.length > 0) {
        profiles.push(prof)
        if (prof.rx.length > maxLen) {
          maxLen = prof.rx.length
          refInterval = prof.intervalMinutes || (prof.rx.length > 48 ? 5 : 60)
        }
        if (prof.timestamps && prof.timestamps.length > refTimestamps.length) {
          refTimestamps = prof.timestamps
        }
      }
    }

    if (maxLen === 0) {
      return {
        rx: [],
        tx: [],
        timestamps: [],
        intervalMinutes: 5,
        peakRx: 0,
        peakTx: 0,
        activeSites: activeSites,
        isFiltered: (selectedSites.length > 0),
        totalLen: 0
      }
    }

    var totalRx = []
    var totalTx = []
    for (var z = 0; z < maxLen; z++) {
      totalRx.push(0)
      totalTx.push(0)
    }

    for (var p = 0; p < profiles.length; p++) {
      var pRx = profiles[p].rx || []
      var pTx = profiles[p].tx || []
      var offset = maxLen - pRx.length
      for (var i = 0; i < pRx.length; i++) {
        var dst = offset + i
        totalRx[dst] = Math.round((totalRx[dst] + pRx[i]) * 100) / 100
        if (pTx[i] !== undefined) totalTx[dst] = Math.round((totalTx[dst] + pTx[i]) * 100) / 100
      }
    }

    var peakRx = 0
    var peakTx = 0
    for (var k = 0; k < maxLen; k++) {
      if (totalRx[k] > peakRx) peakRx = totalRx[k]
      if (totalTx[k] > peakTx) peakTx = totalTx[k]
    }

    return {
      rx: totalRx,
      tx: totalTx,
      timestamps: refTimestamps.length === maxLen ? refTimestamps : [],
      intervalMinutes: refInterval,
      peakRx: peakRx,
      peakTx: peakTx,
      activeSites: activeSites,
      isFiltered: (selectedSites.length > 0),
      totalLen: maxLen
    }
  }

  function _timestampForIndex(idx) {
    var tp = root.activeThroughput
    var totalLen = (tp && tp.rx && tp.rx.length > 0) ? tp.rx.length : 0
    if (idx < 0 || idx >= totalLen) return 0
    if (tp.timestamps && tp.timestamps.length === totalLen && Number(tp.timestamps[idx]) > 0) {
      return Number(tp.timestamps[idx])
    }
    var intervalMins = tp.intervalMinutes || (totalLen > 48 ? 5 : 60)
    var minsAgo = (totalLen - 1 - idx) * intervalMins
    var nowMs = Date.now()
    if (intervalMins === 5) {
      nowMs = Math.floor(nowMs / (5 * 60 * 1000)) * (5 * 60 * 1000)
    }
    return nowMs - minsAgo * 60 * 1000
  }

  function getThroughputDate(idx) {
    var tsMs = _timestampForIndex(idx)
    if (!tsMs) return ""
    var target = new Date(tsMs)
    var days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    return days[target.getDay()] + ", " + months[target.getMonth()] + " " + target.getDate() + ", " + target.getFullYear()
  }

  function getThroughputTime(idx) {
    var tsMs = _timestampForIndex(idx)
    if (!tsMs) return ""
    var target = new Date(tsMs)
    var h = target.getHours()
    var m = target.getMinutes()
    var ampm = h >= 12 ? "PM" : "AM"
    var h12 = h % 12
    if (h12 === 0) h12 = 12
    var hPad = (h12 < 10 ? "0" : "") + h12
    var mPad = (m < 10 ? "0" : "") + m
    var minsAgo = Math.max(0, Math.round((Date.now() - tsMs) / 60000))
    var hours = Math.floor(minsAgo / 60)
    var remMins = minsAgo % 60
    var rel = minsAgo <= 2 ? "Now" : (minsAgo < 60 ? (minsAgo + "m ago") : (remMins === 0 ? (hours + "h ago") : (hours + "h " + remMins + "m ago")))
    return hPad + ":" + mPad + " " + ampm + " (" + rel + ")"
  }


        spacing: Style.space(10)

        // KPI Grid (4 status displays on Overview page only)
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(10)

          StatBlock {
            label: "WAN FLEET HEALTH"
            value: (root.fleetData && root.fleetData.severity === "critical") ? "Degraded" : ((root.fleetData && root.fleetData.severity === "warning") ? "Warning" : "100%")
            subvalue: (root.fleetData && root.fleetData.message) ? root.fleetData.message : "0 Failovers active"
            valColor: (root.fleetData && root.fleetData.severity === "critical") ? root.urgent : ((root.fleetData && root.fleetData.severity === "warning") ? root.backup : root.healthy)
            subColor: valColor
            fontFamily: root.fontFamily
            iconText: ""
          }

          StatBlock {
            label: "FLEET CLIENTS"
            value: String(root.fleetData && root.fleetData.network && root.fleetData.network.clientCount !== undefined ? root.fleetData.network.clientCount : 0)
            subvalue: String(root.fleetData && root.fleetData.network && root.fleetData.network.wifiClients !== undefined ? root.fleetData.network.wifiClients : 0) + " WiFi · " + String(root.fleetData && root.fleetData.network && root.fleetData.network.wiredClients !== undefined ? root.fleetData.network.wiredClients : 0) + " Wired"
            valColor: root.accent
            fontFamily: root.fontFamily
            iconText: ""
          }

          StatBlock {
            label: "HARDWARE FLEET"
            value: String(root.fleetData && root.fleetData.network && root.fleetData.network.deviceCount !== undefined ? root.fleetData.network.deviceCount : 0)
            subvalue: String(root.fleetData && root.fleetData.network ? (root.fleetData.network.offlineCount || 0) : 0) + " Offline · " + String(root.fleetData && root.fleetData.network ? (root.fleetData.network.updateCount || 0) : 0) + " Updates"
            valColor: root.foreground
            fontFamily: root.fontFamily
            iconText: ""
          }

          StatBlock {
            label: "SITES OPERATIONAL"
            value: String(root.fleetData && root.fleetData.sites ? root.fleetData.sites.filter(function(s) { return s && s.status !== "down"; }).length : 0) + "/" + String(root.fleetData && root.fleetData.sites ? root.fleetData.sites.length : 0)
            subvalue: (root.fleetData && root.fleetData.sites && root.fleetData.sites.some(function(s) { return s && s.status === "down"; })) ? "Sites offline" : "All gateways online"
            valColor: (root.fleetData && root.fleetData.sites && root.fleetData.sites.some(function(s) { return s && s.status === "down"; })) ? root.urgent : root.healthy
            subColor: valColor
            fontFamily: root.fontFamily
            iconText: ""
          }
        }

        // Two-column Overview & Mesh Split
        RowLayout {
          Layout.fillWidth: true
          Layout.fillHeight: true
          spacing: Style.space(12)

        // Left Column: Throughput Timeline & Client Distribution
        ColumnLayout {
          Layout.fillWidth: true
          Layout.fillHeight: true
          Layout.preferredWidth: 6
          spacing: Style.space(10)

          // 24h Traffic Chart
          SectionCard {
            id: wanThroughputCard
            title: "24-HOUR WAN THROUGHPUT"
            subtitle: {
              var tp = root.activeThroughput
              var names = (tp.activeSites || []).map(function(s) { return s.name })
              var siteNames = names.length === 0 ? "All Managed Sites" : (names.length <= 3 ? names.join(" · ") : (names.slice(0, 3).join(" · ") + " · +" + (names.length - 3) + " more"))
              if (!tp.rx || tp.rx.length < 2) return siteNames + " · No 24h WAN history available"
              var intervalNote = " · " + (tp.intervalMinutes || 5) + "m intervals"
              return siteNames + intervalNote + " · Peak: " + Model.formatRate(tp.peakRx) + "bps DL / " + Model.formatRate(tp.peakTx) + "bps UL"
            }
            iconText: ""
            titleColor: root.foreground
            badgeText: root.selectedSiteIds.length > 0
              ? ("FILTERED (" + root.selectedSiteIds.length + ")")
              : "REAL-TIME"
            badgeColor: root.selectedSiteIds.length > 0 ? root.accent : root.healthy
            fontFamily: root.fontFamily
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: 4

            Canvas {
              id: chartCanvas
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.minimumHeight: Style.space(160)
              Layout.margins: Style.space(8)

              onWidthChanged: requestPaint()
              onHeightChanged: requestPaint()

              Connections {
                target: root
                function onFleetDataChanged() { chartCanvas.requestPaint() }
                function onSelectedSiteIdsChanged() { chartCanvas.requestPaint() }
                function onChartHoverIndexChanged() { chartCanvas.requestPaint() }
              }

              onPaint: {
                var ctx = getContext("2d")
                if (!ctx) return
                ctx.reset()
                var w = width
                var h = height
                if (w <= 50 || h <= 40) return

                var tp = root.activeThroughput
                var rxData = tp.rx || []
                var txData = tp.tx || []
                if (rxData.length < 2) {
                  ctx.strokeStyle = root.isLightTheme ? "#cbd5e1" : "#2a324b"
                  ctx.lineWidth = 0.5
                  ctx.setLineDash([4, 4])
                  ctx.beginPath()
                  ctx.moveTo(12, h / 2)
                  ctx.lineTo(w - 12, h / 2)
                  ctx.stroke()
                  ctx.setLineDash([])
                  ctx.fillStyle = root.dim
                  ctx.font = "11px " + root.fontFamily
                  ctx.textAlign = "center"
                  ctx.fillText("No 24-hour WAN throughput history available for selected site(s)", w / 2, h / 2 - 8)
                  ctx.textAlign = "left"
                  return
                }

                var maxVal = Model.computeNiceChartMax(tp.peakRx, tp.peakTx)
                ctx.font = "8px " + root.fontFamily
                var topLbl = Model.formatRate(maxVal)
                var leftPad = Math.max(36, Math.min(56, Math.ceil(ctx.measureText(topLbl).width) + 12))
                if (Math.abs(root.chartLeftPad - leftPad) > 1) root.chartLeftPad = leftPad
                var botPad = 18
                var chartW = Math.max(20, w - leftPad - 10)
                var chartH = Math.max(20, h - botPad - 8)

                // Grid lines & Y-axis labels
                ctx.strokeStyle = root.isLightTheme ? "#cbd5e1" : "#2a324b"
                ctx.fillStyle = root.dim
                ctx.lineWidth = 0.5
                var stepVal = maxVal / 4
                for (var g = 0; g <= 4; g++) {
                  var y = 8 + (chartH / 4) * g
                  ctx.beginPath()
                  ctx.moveTo(leftPad, y)
                  ctx.lineTo(w - 10, y)
                  ctx.stroke()
                  var lblVal = Math.max(0, maxVal - g * stepVal)
                  ctx.fillText(g === 4 ? "0" : Model.formatRate(lblVal), 2, y + 3)
                }

                // X-axis time labels
                var timeLabels = ["24h ago", "18h", "12h", "6h", "Now"]
                for (var t = 0; t < timeLabels.length; t++) {
                  var tx = leftPad + (chartW / 4) * t
                  ctx.fillText(timeLabels[t], tx - (t === 4 ? 18 : 10), h - 3)
                }

                // Draw Download Curve
                ctx.beginPath()
                var step = chartW / (rxData.length - 1)
                for (var i = 0; i < rxData.length; i++) {
                  var px = leftPad + i * step
                  var py = 8 + chartH - Math.min(1.0, (rxData[i] / maxVal)) * chartH
                  if (i === 0) ctx.moveTo(px, py)
                  else ctx.lineTo(px, py)
                }
                ctx.strokeStyle = root.accent
                ctx.lineWidth = 2.0
                ctx.stroke()

                // Download gradient fill
                var grad = ctx.createLinearGradient(0, 8, 0, 8 + chartH)
                grad.addColorStop(0, Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35))
                grad.addColorStop(1, Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.02))
                ctx.lineTo(leftPad + chartW, 8 + chartH)
                ctx.lineTo(leftPad, 8 + chartH)
                ctx.closePath()
                ctx.fillStyle = grad
                ctx.fill()

                // Draw Upload Curve
                if (txData.length === rxData.length) {
                  ctx.beginPath()
                  for (var j = 0; j < txData.length; j++) {
                    var txX = leftPad + j * step
                    var txY = 8 + chartH - Math.min(1.0, (txData[j] / maxVal)) * chartH
                    if (j === 0) ctx.moveTo(txX, txY)
                    else ctx.lineTo(txX, txY)
                  }
                  ctx.strokeStyle = root.healthy
                  ctx.lineWidth = 1.5
                  ctx.stroke()
                }

                // Vertical scrub line and highlight dots on hover
                if (root.chartHoverIndex >= 0 && root.chartHoverIndex < rxData.length) {
                  var hx = leftPad + root.chartHoverIndex * step
                  var hrxY = 8 + chartH - Math.min(1.0, (rxData[root.chartHoverIndex] / maxVal)) * chartH
                  var htxY = 8 + chartH - Math.min(1.0, ((txData[root.chartHoverIndex] || 0) / maxVal)) * chartH

                  ctx.save()
                  ctx.beginPath()
                  ctx.strokeStyle = root.isLightTheme ? "#94a3b8" : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.7)
                  ctx.lineWidth = 1.0
                  ctx.setLineDash([3, 3])
                  ctx.moveTo(hx, 8)
                  ctx.lineTo(hx, 8 + chartH)
                  ctx.stroke()
                  ctx.restore()

                  // Download halo and dot
                  ctx.beginPath()
                  ctx.arc(hx, hrxY, 6, 0, 2 * Math.PI)
                  ctx.fillStyle = Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35)
                  ctx.fill()
                  ctx.beginPath()
                  ctx.arc(hx, hrxY, 3.5, 0, 2 * Math.PI)
                  ctx.fillStyle = root.accent
                  ctx.fill()

                  // Upload halo and dot
                  if (txData.length > root.chartHoverIndex) {
                    ctx.beginPath()
                    ctx.arc(hx, htxY, 5, 0, 2 * Math.PI)
                    ctx.fillStyle = Qt.rgba(root.healthy.r, root.healthy.g, root.healthy.b, 0.35)
                    ctx.fill()
                    ctx.beginPath()
                    ctx.arc(hx, htxY, 3, 0, 2 * Math.PI)
                    ctx.fillStyle = root.healthy
                    ctx.fill()
                  }
                }
              }

              MouseArea {
                id: chartMouseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.CrossCursor

                onPositionChanged: function(mouse) {
                  var tp = root.activeThroughput
                  if (!tp.rx || tp.rx.length < 2) return
                  var leftPad = root.chartLeftPad
                  var rightPad = 10
                  var chartW = chartCanvas.width - leftPad - rightPad
                  if (chartW <= 0) return
                  var maxIdx = tp.rx.length - 1
                  var clampedX = Math.max(leftPad, Math.min(chartCanvas.width - rightPad, mouse.x))
                  var ratio = (clampedX - leftPad) / chartW
                  var idx = Math.max(0, Math.min(maxIdx, Math.round(ratio * maxIdx)))
                  root.chartHoverIndex = idx
                  root.chartHoverMouseX = mouse.x
                  root.chartHoverMouseY = mouse.y
                  chartCanvas.requestPaint()
                }

                onExited: {
                  root.chartHoverIndex = -1
                  chartCanvas.requestPaint()
                }
              }

              // Info card tooltip
              Rectangle {
                id: infoCard
                visible: root.chartHoverIndex >= 0
                enabled: false
                z: 100
                width: cardLayout.implicitWidth + Style.space(18)
                height: cardLayout.implicitHeight + Style.space(16)
                radius: 6
                color: root.isLightTheme ? "#ffffff" : "#161b2a"
                border.width: 1
                border.color: root.accent

                x: {
                  var targetX = root.chartHoverMouseX + 16
                  if (targetX + width > chartCanvas.width - 8) {
                    targetX = root.chartHoverMouseX - width - 16
                  }
                  return Math.max(8, Math.min(chartCanvas.width - width - 8, targetX))
                }
                y: {
                  var targetY = root.chartHoverMouseY - height / 2
                  return Math.max(8, Math.min(chartCanvas.height - height - 8, targetY))
                }

                ColumnLayout {
                  id: cardLayout
                  anchors.fill: parent
                  anchors.margins: Style.space(8)
                  spacing: Style.space(4)

                  // Date & Time row
                  RowLayout {
                    spacing: Style.space(6)
                    Text {
                      textFormat: Text.PlainText;
                      text: ""
                      color: root.accent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption - 1
                    }
                    ColumnLayout {
                      spacing: 1
                      Text {
                        textFormat: Text.PlainText;
                        text: root.getThroughputDate(root.chartHoverIndex)
                        color: root.foreground
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption - 1
                        font.bold: true
                      }
                      Text {
                        textFormat: Text.PlainText;
                        text: root.getThroughputTime(root.chartHoverIndex)
                        color: root.dim
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption - 2
                      }
                    }
                  }

                  Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: root.outline
                  }

                  // Download speed row
                  RowLayout {
                    spacing: Style.space(6)
                    Rectangle {
                      width: 7
                      height: 7
                      radius: 3.5
                      color: root.accent
                    }
                    Text {
                      textFormat: Text.PlainText;
                      text: "Download:"
                      color: root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption - 1
                    }
                    Text {
                      textFormat: Text.PlainText;
                      text: Model.formatRate((root.activeThroughput.rx && root.activeThroughput.rx[root.chartHoverIndex] !== undefined) ? root.activeThroughput.rx[root.chartHoverIndex] : 0) + "bps"
                      color: root.accent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption - 1
                      font.bold: true
                      Layout.alignment: Qt.AlignRight
                    }
                  }

                  // Upload speed row
                  RowLayout {
                    spacing: Style.space(6)
                    Rectangle {
                      width: 7
                      height: 7
                      radius: 3.5
                      color: root.healthy
                    }
                    Text {
                      textFormat: Text.PlainText;
                      text: "Upload:"
                      color: root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption - 1
                    }
                    Text {
                      textFormat: Text.PlainText;
                      text: Model.formatRate((root.activeThroughput.tx && root.activeThroughput.tx[root.chartHoverIndex] !== undefined) ? root.activeThroughput.tx[root.chartHoverIndex] : 0) + "bps"
                      color: root.healthy
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption - 1
                      font.bold: true
                      Layout.alignment: Qt.AlignRight
                    }
                  }

                  // Scope indicator
                  RowLayout {
                    visible: root.selectedSiteIds.length > 0
                    spacing: 4
                    Text {
                      textFormat: Text.PlainText;
                      text: " " + (root.activeThroughput.activeSites.length === 1 ? root.activeThroughput.activeSites[0].name : (root.activeThroughput.activeSites.length + " sites filtered"))
                      color: root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption - 3
                      elide: Text.ElideRight
                      Layout.maximumWidth: Style.space(160)
                    }
                  }
                }
              }
            }

            // Legend
            RowLayout {
              Layout.alignment: Qt.AlignRight
              Layout.rightMargin: Style.space(8)
              Layout.bottomMargin: Style.space(8)
              spacing: Style.space(12)

              RowLayout {
                spacing: 4
                Rectangle { width: 8; height: 8; radius: 4; color: root.accent }
                Text { textFormat: Text.PlainText; text: "Download (RX)"; color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.caption - 2 }
              }

              RowLayout {
                spacing: 4
                Rectangle { width: 8; height: 8; radius: 4; color: root.healthy }
                Text { textFormat: Text.PlainText; text: "Upload (TX)"; color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.caption - 2 }
              }
            }
          }

          // Client Density Breakdown
          SectionCard {
            title: "CLIENT DENSITY BY BAND & SITE"
            subtitle: String(root.fleetData && root.fleetData.network ? (root.fleetData.network.clientCount || 0) : 0) + " clients across " + String(root.fleetData && root.fleetData.network ? (root.fleetData.network.deviceCount || 0) : 0) + " managed devices"
            iconText: ""
            titleColor: root.foreground
            fontFamily: root.fontFamily
            Layout.fillWidth: true

            ColumnLayout {
              Layout.fillWidth: true
              Layout.topMargin: Style.space(2)
              spacing: Style.space(5)

              readonly property int totalClients: root.fleetData && root.fleetData.network && root.fleetData.network.clientCount !== undefined ? root.fleetData.network.clientCount : 0
              readonly property int wifiClients: root.fleetData && root.fleetData.network && root.fleetData.network.wifiClients !== undefined ? root.fleetData.network.wifiClients : 0
              readonly property int wiredClients: root.fleetData && root.fleetData.network && root.fleetData.network.wiredClients !== undefined ? root.fleetData.network.wiredClients : 0

              Text {
                textFormat: Text.PlainText;
                text: "WiFi Wireless Clients (" + parent.wifiClients + " clients · " + (parent.totalClients > 0 ? Math.round(parent.wifiClients / parent.totalClients * 100) : 0) + "%)"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption - 1
                font.bold: true
                Layout.fillWidth: true
              }
              Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Style.space(8)
                radius: 4
                color: root.track
                Rectangle {
                  width: Math.max(0, parent.width * (parent.parent.totalClients > 0 ? (parent.parent.wifiClients / parent.parent.totalClients) : 0))
                  height: parent.height
                  radius: 4
                  color: root.accent
                }
              }

              Text {
                textFormat: Text.PlainText;
                text: "Wired Ethernet Clients (" + parent.wiredClients + " clients · " + (parent.totalClients > 0 ? Math.round(parent.wiredClients / parent.totalClients * 100) : 0) + "%)"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption - 1
                font.bold: true
                Layout.fillWidth: true
              }
              Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Style.space(8)
                radius: 4
                color: root.track
                Rectangle {
                  width: Math.max(0, parent.width * (parent.parent.totalClients > 0 ? (parent.parent.wiredClients / parent.parent.totalClients) : 0))
                  height: parent.height
                  radius: 4
                  color: root.backup
                }
              }

              Text {
                textFormat: Text.PlainText
                text: {
                  var bands = (root.fleetData && root.fleetData.spectrum && root.fleetData.spectrum.bands) ? root.fleetData.spectrum.bands : []
                  if (bands.length > 0) {
                    return bands.map(function(b) { return b.band + " (" + b.utilization + "% util)" }).join(" · ")
                  }
                  return String(root.fleetData && root.fleetData.sites ? root.fleetData.sites.length : 0) + " managed sites · Live fleet distribution"
                }
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption - 2
                elide: Text.ElideRight
                Layout.fillWidth: true
              }
            }
          }
        }

        // Right Column: Site Matrix & ISP Telemetry
        ColumnLayout {
          Layout.fillWidth: true
          Layout.fillHeight: true
          Layout.preferredWidth: 4
          spacing: Style.space(10)

          // Site Magic SD-WAN Card
          SectionCard {
            visible: Boolean(root.fleetData && root.fleetData.sdwan && root.fleetData.sdwan.available)
            title: "SITE MAGIC SD-WAN"
            subtitle: (root.fleetData && root.fleetData.sdwan && root.fleetData.sdwan.name ? root.fleetData.sdwan.name : ((root.fleetData && root.fleetData.sites && root.fleetData.sites.length > 0) ? root.fleetData.sites[0].name + " Mesh" : "Inter-Site Mesh")) + " · Zero-Trust Inter-Site Mesh"
            iconText: ""
            titleColor: root.foreground
            fontFamily: root.fontFamily
            badgeText: (root.fleetData && root.fleetData.sdwan && root.fleetData.sdwan.status === "connected") ? "MESH ACTIVE" : "DEGRADED"
            badgeColor: (root.fleetData && root.fleetData.sdwan && root.fleetData.sdwan.status === "connected") ? root.healthy : root.backup
            Layout.fillWidth: true

            Column {
              Layout.fillWidth: true
              width: parent.width
              spacing: Style.space(8)

              // Inter-Site Bridge Visualizer
              Rectangle {
                width: parent.width
                height: Style.space(52)
                radius: 4
                color: root.track
                border.width: 1
                border.color: root.outline

                RowLayout {
                  anchors.fill: parent
                  anchors.margins: Style.space(8)
                  spacing: Style.space(8)

                  // Site A Node
                  ColumnLayout {
                    spacing: 2
                    RowLayout {
                      spacing: 4
                      Rectangle { width: 6; height: 6; radius: 3; color: root.healthy }
                      Text {
                        textFormat: Text.PlainText;
                        text: (root.fleetData && root.fleetData.sdwan && root.fleetData.sdwan.connections && root.fleetData.sdwan.connections.length > 0) ? root.fleetData.sdwan.connections[0].siteA : (root.fleetData && root.fleetData.sites && root.fleetData.sites.length > 0 ? root.fleetData.sites[0].name : "Primary Site")
                        color: root.foreground
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption - 1
                        font.bold: true
                        elide: Text.ElideRight
                        Layout.maximumWidth: Style.space(120)
                      }
                    }
                    Text {
                      textFormat: Text.PlainText;
                      text: (root.fleetData && root.fleetData.sdwan && root.fleetData.sdwan.connections && root.fleetData.sdwan.connections.length > 0) ? root.fleetData.sdwan.connections[0].subnetA : (root.fleetData && root.fleetData.sites && root.fleetData.sites.length > 0 && root.fleetData.sites[0].gatewayIp ? root.fleetData.sites[0].gatewayIp + "/24" : "Direct Gateway Link")
                      color: root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption - 3
                      elide: Text.ElideRight
                      Layout.maximumWidth: Style.space(120)
                    }
                  }

                  // Center Tunnel Bridge
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    RowLayout {
                      Layout.alignment: Qt.AlignHCenter
                      spacing: 4
                      Text { textFormat: Text.PlainText; text: "⇄"; color: root.accent; font.family: root.fontFamily; font.pixelSize: 10 }
                      Text {
                        textFormat: Text.PlainText;
                        text: (root.fleetData && root.fleetData.sdwan && root.fleetData.sdwan.ping !== undefined ? (root.fleetData.sdwan.ping < 1 ? "<1 ms" : root.fleetData.sdwan.ping + " ms") : "<1 ms")
                        color: root.accent
                        font.family: root.fontFamily
                        font.pixelSize: 9
                        font.bold: true
                      }
                      Text { textFormat: Text.PlainText; text: "⇄"; color: root.accent; font.family: root.fontFamily; font.pixelSize: 10 }
                    }
                    Rectangle {
                      Layout.fillWidth: true
                      height: 2
                      color: root.accent
                    }
                  }

                  // Site B Node
                  ColumnLayout {
                    spacing: 2
                    Layout.alignment: Qt.AlignRight
                    RowLayout {
                      spacing: 4
                      Rectangle { width: 6; height: 6; radius: 3; color: root.healthy }
                      Text {
                        textFormat: Text.PlainText;
                        text: (root.fleetData && root.fleetData.sdwan && root.fleetData.sdwan.connections && root.fleetData.sdwan.connections.length > 0) ? root.fleetData.sdwan.connections[0].siteB : (root.fleetData && root.fleetData.sites && root.fleetData.sites.length > 1 ? root.fleetData.sites[1].name : "Secondary Site")
                        color: root.foreground
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption - 1
                        font.bold: true
                        elide: Text.ElideRight
                        Layout.maximumWidth: Style.space(120)
                      }
                    }
                    Text {
                      textFormat: Text.PlainText;
                      text: (root.fleetData && root.fleetData.sdwan && root.fleetData.sdwan.connections && root.fleetData.sdwan.connections.length > 0) ? root.fleetData.sdwan.connections[0].subnetB : (root.fleetData && root.fleetData.sites && root.fleetData.sites.length > 1 && root.fleetData.sites[1].gatewayIp ? root.fleetData.sites[1].gatewayIp + "/24" : "Direct Gateway Link")
                      color: root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption - 3
                      elide: Text.ElideRight
                      Layout.maximumWidth: Style.space(120)
                    }
                  }
                }
              }

              Text {
                textFormat: Text.PlainText;
                width: parent.width
                elide: Text.ElideRight
                text: {
                  var conns = (root.fleetData && root.fleetData.sdwan && root.fleetData.sdwan.connections) ? root.fleetData.sdwan.connections : []
                  var base = "Cross-subnet mesh routing active · WireGuard encrypted transport"
                  return conns.length > 1 ? (conns.length + " active tunnels · " + base) : base
                }
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption - 2
              }
            }
          }

          SectionCard {
            title: "MANAGED SITE MATRIX"
            subtitle: root.selectedSiteIds.length > 0
              ? "Filtering " + root.selectedSiteIds.length + " of " + (root.fleetData && root.fleetData.sites ? root.fleetData.sites.length : 0) + " sites · Click site to toggle"
              : "Active gateways, public IPs, and ISPs · Click site to filter throughput"
            iconText: ""
            titleColor: root.foreground
            fontFamily: root.fontFamily
            badgeText: root.selectedSiteIds.length > 0 ? (root.selectedSiteIds.length + " FILTERED") : "ALL SITES"
            badgeColor: root.selectedSiteIds.length > 0 ? root.accent : root.dim
            Layout.fillWidth: true
            Layout.fillHeight: true

            Flickable {
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.preferredHeight: 1
              Layout.margins: Style.space(6)
              contentWidth: width
              contentHeight: siteMatrixCol.childrenRect.height + Style.space(16)
              clip: true

              Column {
                id: siteMatrixCol
                width: parent.width
                spacing: Style.space(8)

                // Filter Active Reset Banner
                Rectangle {
                  visible: root.selectedSiteIds.length > 0
                  width: parent.width
                  height: 24
                  radius: 3
                  color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.15)
                  border.width: 1
                  border.color: root.accent

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8

                    Text {
                      textFormat: Text.PlainText;
                      text: " Filter active: showing " + root.selectedSiteIds.length + " site(s)"
                      color: root.accent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption - 2
                      font.bold: true
                      Layout.fillWidth: true
                    }

                    Text {
                      textFormat: Text.PlainText;
                      text: "✕ Reset filter"
                      color: resetMouse.containsMouse ? root.foreground : root.accent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption - 2
                      font.bold: true

                      MouseArea {
                        id: resetMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.clearSiteSelection()
                      }
                    }
                  }
                }

                Text {
                  textFormat: Text.PlainText;
                  visible: !root.fleetData || !root.fleetData.sites || root.fleetData.sites.length === 0
                  text: "Loading managed sites telemetry..."
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  horizontalAlignment: Text.AlignHCenter
                  width: parent.width
                  topPadding: Style.space(20)
                }

                Repeater {
                  model: root.fleetData && root.fleetData.sites ? root.fleetData.sites : []
                  delegate: Rectangle {
                    required property var modelData
                    readonly property bool isSelected: root.isSiteSelected(modelData)
                    width: siteMatrixCol.width
                    height: siteCol.childrenRect.height + Style.space(12)
                    radius: 4
                    color: isSelected
                      ? (root.isLightTheme ? "#e8effe" : "#1a2540")
                      : (siteCardMouse.containsMouse ? root.cardHover : root.track)
                    border.width: isSelected ? 2 : 1
                    border.color: isSelected
                      ? root.accent
                      : (siteCardMouse.containsMouse ? root.dim : root.outline)

                    MouseArea {
                      id: siteCardMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        root.toggleSiteSelection(modelData)
                      }
                    }

                    Column {
                      id: siteCol
                      anchors.left: parent.left
                      anchors.right: parent.right
                      anchors.top: parent.top
                      anchors.margins: Style.space(6)
                      spacing: Style.space(3)

                      RowLayout {
                        width: parent.width
                        spacing: Style.space(6)

                        Rectangle {
                          width: 8
                          height: 8
                          radius: 4
                          Layout.alignment: Qt.AlignVCenter
                          color: modelData.status === "down" ? root.urgent : (modelData.status === "backup" ? root.backup : root.healthy)
                        }

                        Text {
                          textFormat: Text.PlainText;
                          text: modelData.name || "Site"
                          color: root.foreground
                          font.family: root.fontFamily
                          font.pixelSize: Style.font.caption
                          font.bold: true
                          Layout.fillWidth: true
                          Layout.minimumWidth: 0
                          elide: Text.ElideRight
                          Layout.alignment: Qt.AlignVCenter
                        }

                        // Filter Pill
                        Rectangle {
                          Layout.preferredHeight: 16
                          Layout.preferredWidth: filterBadgeText.implicitWidth + 8
                          radius: 2
                          Layout.alignment: Qt.AlignVCenter
                          color: isSelected ? root.accent : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.15)
                          border.width: 1
                          border.color: isSelected ? root.accent : root.outline

                          Text {
                            textFormat: Text.PlainText;
                            id: filterBadgeText
                            anchors.centerIn: parent
                            text: isSelected ? "✓ FILTERED" : "FILTER"
                            color: isSelected ? root.accentForeground : root.dim
                            font.family: root.fontFamily
                            font.pixelSize: 8
                            font.bold: true
                          }
                        }

                        Rectangle {
                          Layout.preferredHeight: 16
                          Layout.preferredWidth: statusTextTag.implicitWidth + 8
                          radius: 2
                          Layout.alignment: Qt.AlignVCenter
                          color: modelData.status === "down" ? Qt.rgba(root.urgent.r, root.urgent.g, root.urgent.b, 0.2) : (modelData.status === "backup" ? Qt.rgba(root.backup.r, root.backup.g, root.backup.b, 0.2) : Qt.rgba(root.healthy.r, root.healthy.g, root.healthy.b, 0.2))
                          Text {
                            textFormat: Text.PlainText;
                            id: statusTextTag
                            anchors.centerIn: parent
                            text: modelData.status === "down" ? "OFFLINE" : (modelData.status === "backup" ? "BACKUP WAN" : "ONLINE")
                            color: modelData.status === "down" ? root.urgent : (modelData.status === "backup" ? root.backup : root.healthy)
                            font.family: root.fontFamily
                            font.pixelSize: 8
                            font.bold: true
                          }
                        }
                      }

                      Text {
                        textFormat: Text.PlainText;
                        width: parent.width
                        text: (modelData.gatewayModel || "Gateway") + " · IP: " + (modelData.gatewayIp || "DHCP") + " · ISP: " + (modelData.isp || "Unknown ISP")
                        color: root.dim
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption - 2
                        elide: Text.ElideRight
                      }

                      Row {
                        width: parent.width
                        spacing: Style.space(10)

                        Text {
                          textFormat: Text.PlainText;
                          text: " " + (modelData.clientCount || 0) + " clients"
                          color: root.foreground
                          font.family: root.fontFamily
                          font.pixelSize: Style.font.caption - 2
                        }

                        Text {
                          textFormat: Text.PlainText;
                          text: " " + (modelData.deviceCount || 0) + " devices" + (modelData.offlineCount > 0 ? (" (" + modelData.offlineCount + " off)") : "")
                          color: modelData.offlineCount > 0 ? root.urgent : root.foreground
                          font.family: root.fontFamily
                          font.pixelSize: Style.font.caption - 2
                        }

                        Text {
                          textFormat: Text.PlainText;
                          text: " " + (modelData.wanUptime || 100) + "% uptime"
                          color: root.healthy
                          font.family: root.fontFamily
                          font.pixelSize: Style.font.caption - 2
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
