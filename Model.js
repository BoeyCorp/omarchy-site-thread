.pragma library

function parse(raw, fallback) {
  try { return JSON.parse(String(raw || "")) }
  catch (e) { return fallback }
}

function safe(value, fallback) {
  if (value === undefined || value === null || value === "") return fallback || ""
  return String(value).replace(/[<>]/g, "")
}

function isSafeWebUrl(raw) {
  var u = String(raw || "").trim()
  if (!u || /\s/.test(u)) return false
  var lower = u.toLowerCase()
  return lower.indexOf("https://") === 0 || lower.indexOf("http://") === 0
}

function normalizeWebUrl(raw) {
  var u = String(raw || "").trim()
  if (!u || /\s/.test(u)) return ""
  var lower = u.toLowerCase()
  if (lower.indexOf("https://") === 0 || lower.indexOf("http://") === 0) return u
  if (/^[A-Za-z0-9._:-]+$/.test(u)) return "https://" + u
  return ""
}

function tabLabel(index, cloud) {
  return (cloud ? ["Overview", "Sites", "Issues"] : ["Overview", "Network", "Protect", "Issues"])[index] || "Overview"
}

function siteColor(status, healthy, backup, urgent) {
  if (String(status) === "down") return urgent
  if (String(status) === "backup") return backup
  return healthy
}

function severityIcon(severity) {
  if (severity === "critical") return "\uf071"
  if (severity === "warning") return "\uf06a"
  return "\uf233"
}

function summarySubtitle(data) {
  if (!data || !data.connected) return "Not connected"
  var site = safe(data.site, "Default")
  var host = safe(data.host, "UniFi")
  return site + "  ·  " + host
}

function formatAge(sec) {
  if (sec === undefined || sec === null || sec < 0) return ""
  if (sec < 8) return "Refreshed just now"
  if (sec < 60) return "Refreshed " + Math.floor(sec) + "s ago"
  if (sec < 3600) return "Refreshed " + Math.floor(sec / 60) + "m ago"
  return "Refreshed " + Math.floor(sec / 3600) + "h ago"
}

function formatDuration(sec) {
  if (!sec || sec <= 0) return "< 1m"
  var m = Math.floor(sec / 60)
  var h = Math.floor(m / 60)
  var d = Math.floor(h / 24)
  if (d > 0) return d + "d " + (h % 24) + "h"
  if (h > 0) return h + "h " + (m % 60) + "m"
  if (m > 0) return m + "m"
  return Math.floor(sec) + "s"
}

function timeAgo(timestampSec) {
  if (!timestampSec) return ""
  var nowSec = Math.floor(Date.now() / 1000)
  var diff = Math.max(0, nowSec - timestampSec)
  if (diff <= 10) return "just now"
  return formatDuration(diff) + " ago"
}

function renderAsciiMap() {
  var mapRows = [
    "       ..                ......                 ..        ",
    "   .######.   .....     .######.   .#######.   .###.      ",
    "  .########..######.   .########. .#########. .#####.    ",
    "  .################.   .####################..#######.    ",
    "   .##############.     .###################.########.    ",
    "    .############.       .#################.#########.    ",
    "      .########.          .###############.  .######.     ",
    "       .######.            .#############.    .####.      ",
    "        .####.              .###########.      .##.       ",
    "         .##.     .####.     .#########.                  ",
    "                 .######.     .#######.         .#####.   ",
    "                .########.     .#####.         .#######.  ",
    "                 .######.       .###.           .#####.   ",
    "                  .####.         .#.             .###.    "
  ]
  return mapRows.join("\n")
}

function renderAsciiGlobe(rotDeg) {
  var width = 44
  var height = 18
  var aspect = 1.95
  var rotRad = (rotDeg * Math.PI) / 180
  var out = []

  function isLand(lat, lon) {
    lon = ((lon + 180) % 360 + 360) % 360 - 180
    if (lat > 15 && lat < 72 && lon > -168 && lon < -52) return true
    if (lat > -55 && lat <= 12 && lon > -82 && lon < -34) return true
    if (lat > 35 && lat < 72 && lon > -10 && lon < 45) return true
    if (lat > -35 && lat <= 36 && lon > -18 && lon < 52) return true
    if (lat > 10 && lat < 75 && lon >= 45 && lon < 175) return true
    if (lat > -45 && lat < -10 && lon > 112 && lon < 155) return true
    if (lat < -65) return true
    return false
  }

  for (var yIdx = 0; yIdx < height; yIdx++) {
    var line = ""
    var yNorm = (height / 2 - yIdx) / (height / 2)
    for (var xIdx = 0; xIdx < width; xIdx++) {
      var xNorm = (xIdx - width / 2) / (width / 2) * aspect
      var r2 = xNorm * xNorm + yNorm * yNorm
      if (r2 > 1.0) {
        line += " "
      } else {
        var zNorm = Math.sqrt(1.0 - r2)
        var lat = Math.asin(yNorm) * 180 / Math.PI
        var lon = (Math.atan2(xNorm, zNorm) + rotRad) * 180 / Math.PI
        line += isLand(lat, lon) ? "▒" : "·"
      }
    }
    out.push(line)
  }
  return out.join("\n")
}

function projectSiteGlobe(lat, lon, rotDeg, containerW, containerH) {
  var rotRad = (rotDeg * Math.PI) / 180
  var latRad = (lat * Math.PI) / 180
  var dLon = ((lon - rotDeg + 180) % 360 + 360) % 360 - 180
  var dLonRad = (dLon * Math.PI) / 180

  var z = Math.cos(latRad) * Math.cos(dLonRad)
  if (z <= 0.08) return { visible: false, x: 0, y: 0, z: z }

  var xNorm = Math.cos(latRad) * Math.sin(dLonRad)
  var yNorm = Math.sin(latRad)
  var aspect = 1.95

  var px = (xNorm / aspect + 1.0) * 0.5 * containerW
  var py = (1.0 - yNorm) * 0.5 * containerH
  return { visible: true, x: px, y: py, z: z }
}

function projectSiteMap(lat, lon, containerW, containerH) {
  var px = ((lon + 180) / 360) * containerW
  var py = ((85 - Math.max(-65, Math.min(85, lat))) / 150) * containerH
  return { visible: true, x: px, y: py }
}

function toJsArray(val) {
  if (!val) return []
  if (Array.isArray(val)) return val.slice()
  var res = []
  var len = val.length || 0
  for (var i = 0; i < len; i++) {
    res.push(Number(val[i]) || 0.0)
  }
  return res
}

function formatRate(mbps) {
  if (mbps === undefined || mbps === null || isNaN(mbps)) return "0.0M"
  var val = Number(mbps)
  if (val >= 1000) return (val / 1000).toFixed(1) + "G"
  if (val >= 100) return Math.round(val) + "M"
  if (val >= 0.1) return val.toFixed(1) + "M"
  if (val > 0) return Math.max(1, Math.round(val * 1000)) + "K"
  return "0.0M"
}

function computeNiceChartMax(peakRx, peakTx) {
  var peak = Math.max(Number(peakRx) || 0, Number(peakTx) || 0)
  if (peak <= 0) return 1.0
  var target = peak * 1.18
  var exp = Math.floor(Math.log(target) / Math.LN10)
  var base = Math.pow(10, exp)
  var norm = target / base
  var nice = 10
  if (norm <= 1.2) nice = 1.2
  else if (norm <= 1.6) nice = 1.6
  else if (norm <= 2.0) nice = 2.0
  else if (norm <= 2.5) nice = 2.5
  else if (norm <= 3.0) nice = 3.0
  else if (norm <= 4.0) nice = 4.0
  else if (norm <= 5.0) nice = 5.0
  else if (norm <= 6.0) nice = 6.0
  else if (norm <= 8.0) nice = 8.0
  return Math.max(0.2, Math.round(nice * base * 1000) / 1000)
}

function getSiteWanSparkline(site, range) {
  if (!site) return { rx: [], tx: [], timestamps: [], intervalMinutes: 5, currentRx: 0, currentTx: 0, peakRx: 0, peakTx: 0, hasHistory: false }

  // 1. Prioritize real 24-hour throughput history
  var tp24 = getSiteThroughput24h(site)
  if (tp24 && tp24.rx && tp24.rx.length > 0) {
    var r = String(range || "24h").toLowerCase()
    var hours = 24
    if (r.indexOf("12") !== -1) hours = 12
    else if (r.indexOf("6") !== -1) hours = 6
    else if (r.indexOf("1") !== -1 && r.indexOf("12") === -1 && r.indexOf("24") === -1) hours = 1

    var rx = tp24.rx
    var tx = tp24.tx
    var ts = tp24.timestamps || []
    if (hours < 24 && rx.length > 2) {
      var targetLen = Math.max(2, Math.round(rx.length * (hours / 24)))
      var startIdx = Math.max(0, rx.length - targetLen)
      rx = rx.slice(startIdx)
      if (tx.length === tp24.rx.length) {
        tx = tx.slice(startIdx)
      }
      if (ts.length === tp24.rx.length) {
        ts = ts.slice(startIdx)
      }
    }

    var curRx = site.rxRate !== undefined ? Number(site.rxRate) : (rx.length > 0 ? rx[rx.length - 1] : 0)
    var curTx = site.txRate !== undefined ? Number(site.txRate) : (tx.length > 0 ? tx[tx.length - 1] : 0)
    var pRx = 0.0
    var pTx = 0.0
    for (var k = 0; k < rx.length; k++) {
      if (rx[k] > pRx) pRx = rx[k]
      if (tx[k] > pTx) pTx = tx[k]
    }
    return {
      rx: rx,
      tx: tx,
      timestamps: ts,
      intervalMinutes: tp24.intervalMinutes || 5,
      currentRx: Math.round(curRx * 100) / 100,
      currentTx: Math.round(curTx * 100) / 100,
      peakRx: Math.round(pRx * 100) / 100,
      peakTx: Math.round(pTx * 100) / 100,
      hasHistory: true
    }
  }

  var is60s = (range === "60s")
  if (is60s && site.wanHistory60s && site.wanHistory60s.rx && site.wanHistory60s.rx.length > 0) {
    var rx60 = toJsArray(site.wanHistory60s.rx)
    var tx60 = toJsArray(site.wanHistory60s.tx)
    return {
      rx: rx60,
      tx: tx60,
      timestamps: [],
      intervalMinutes: 1,
      currentRx: rx60[rx60.length - 1] || 0,
      currentTx: tx60[tx60.length - 1] || 0,
      peakRx: Math.max.apply(null, rx60.concat([0])),
      peakTx: Math.max.apply(null, tx60.concat([0])),
      hasHistory: true
    }
  }

  if (!is60s && site.wanHistory1h && site.wanHistory1h.rx && site.wanHistory1h.rx.length > 0) {
    var rx1h = toJsArray(site.wanHistory1h.rx)
    var tx1h = toJsArray(site.wanHistory1h.tx)
    return {
      rx: rx1h,
      tx: tx1h,
      timestamps: [],
      intervalMinutes: 5,
      currentRx: rx1h[rx1h.length - 1] || 0,
      currentTx: tx1h[tx1h.length - 1] || 0,
      peakRx: Math.max.apply(null, rx1h.concat([0])),
      peakTx: Math.max.apply(null, tx1h.concat([0])),
      hasHistory: true
    }
  }

  var isDown = String(site.status || "").toLowerCase() === "down"
  var curRx = isDown ? 0.0 : (site.rxRate !== undefined ? Number(site.rxRate) : 0.0)
  var curTx = isDown ? 0.0 : (site.txRate !== undefined ? Number(site.txRate) : 0.0)
  return {
    rx: [],
    tx: [],
    timestamps: [],
    intervalMinutes: 5,
    currentRx: Math.round(curRx * 100) / 100,
    currentTx: Math.round(curTx * 100) / 100,
    peakRx: Math.round(curRx * 100) / 100,
    peakTx: Math.round(curTx * 100) / 100,
    hasHistory: false
  }
}

function getSiteThroughput24h(site) {
  if (!site) return { rx: [], tx: [], timestamps: [], intervalMinutes: 5, currentRx: 0, currentTx: 0, peakRx: 0, peakTx: 0, hasHistory: false }

  // 1. If explicit 24h history is present on the site object
  var rawRx = site.wanHistory24h ? site.wanHistory24h.rx : null
  if (rawRx && rawRx.length >= 2) {
    var rxSrc = toJsArray(rawRx)
    var rawTx = site.wanHistory24h.tx
    var txSrc = (rawTx && rawTx.length === rxSrc.length)
      ? toJsArray(rawTx)
      : rxSrc.map(function() { return 0.0 })
    var tsSrc = (site.wanHistory24h.timestamps && site.wanHistory24h.timestamps.length === rxSrc.length)
      ? toJsArray(site.wanHistory24h.timestamps)
      : []

    var rxHist = rxSrc
    var txHist = txSrc
    var tsHist = tsSrc
    var intervalMins = Number(site.wanHistory24h.intervalMinutes) || (rxSrc.length > 48 ? 5 : 60)

    if (rxSrc.length >= 24 && rxSrc.length < 288 && intervalMins >= 60) {
      rxHist = []
      txHist = []
      tsHist = []
      var srcLen = rxSrc.length
      for (var k = 0; k < 288; k++) {
        var xPos = (k / 287.0) * (srcLen - 1)
        var i0 = Math.floor(xPos)
        var i1 = Math.min(srcLen - 1, i0 + 1)
        var frac = xPos - i0
        var mu = (1.0 - Math.cos(frac * Math.PI)) / 2.0
        var rInterp = rxSrc[i0] * (1.0 - mu) + rxSrc[i1] * mu
        var tInterp = txSrc[i0] * (1.0 - mu) + txSrc[i1] * mu
        rxHist.push(Math.round(rInterp * 100) / 100)
        txHist.push(Math.round(tInterp * 100) / 100)
      }
      rxHist[287] = rxSrc[rxSrc.length - 1]
      txHist[287] = txSrc[txSrc.length - 1]
      intervalMins = 5
    }
    var curRxHist = site.rxRate !== undefined ? Number(site.rxRate) : (rxHist.length > 0 ? rxHist[rxHist.length - 1] : 0.0)
    var curTxHist = site.txRate !== undefined ? Number(site.txRate) : (txHist.length > 0 ? txHist[txHist.length - 1] : 0.0)
    var pRx = 0.0
    var pTx = 0.0
    for (var m = 0; m < rxHist.length; m++) {
      if (rxHist[m] > pRx) pRx = rxHist[m]
      if (txHist[m] > pTx) pTx = txHist[m]
    }
    return {
      rx: rxHist,
      tx: txHist,
      timestamps: tsHist,
      intervalMinutes: intervalMins,
      currentRx: Math.round(curRxHist * 100) / 100,
      currentTx: Math.round(curTxHist * 100) / 100,
      peakRx: Math.round(pRx * 100) / 100,
      peakTx: Math.round(pTx * 100) / 100,
      hasHistory: true
    }
  }

  // No fabricated sine-wave fallback for live sites without history
  var isDown = String(site.status || "").toLowerCase() === "down"
  var curRx = isDown ? 0.0 : (site.rxRate !== undefined ? Number(site.rxRate) : 0.0)
  var curTx = isDown ? 0.0 : (site.txRate !== undefined ? Number(site.txRate) : 0.0)
  return {
    rx: [],
    tx: [],
    timestamps: [],
    intervalMinutes: 5,
    currentRx: Math.round(curRx * 100) / 100,
    currentTx: Math.round(curTx * 100) / 100,
    peakRx: Math.round(curRx * 100) / 100,
    peakTx: Math.round(curTx * 100) / 100,
    hasHistory: false
  }
}

function getFleetThroughput24h(fleetData) {
  var sites = (fleetData && fleetData.sites) ? fleetData.sites : []
  if (sites.length === 0) {
    return { rx: [], tx: [], timestamps: [], intervalMinutes: 5, currentRx: 0, currentTx: 0, peakRx: 0, peakTx: 0, hasHistory: false }
  }
  var maxLen = 0
  var profiles = []
  var refTimestamps = []
  var refInterval = 5
  for (var s = 0; s < sites.length; s++) {
    var prof = getSiteThroughput24h(sites[s])
    if (prof && prof.rx && prof.rx.length > 0) {
      profiles.push(prof)
      if (prof.rx.length > maxLen) {
        maxLen = prof.rx.length
        refInterval = prof.intervalMinutes || 5
      }
      if (prof.timestamps && prof.timestamps.length > refTimestamps.length) {
        refTimestamps = prof.timestamps
      }
    }
  }
  var curRx = sites.reduce(function(acc, s) { return acc + (Number(s.rxRate) || 0) }, 0)
  var curTx = sites.reduce(function(acc, s) { return acc + (Number(s.txRate) || 0) }, 0)
  if (maxLen === 0) {
    return {
      rx: [],
      tx: [],
      timestamps: [],
      intervalMinutes: 5,
      currentRx: Math.round(curRx * 100) / 100,
      currentTx: Math.round(curTx * 100) / 100,
      peakRx: Math.round(curRx * 100) / 100,
      peakTx: Math.round(curTx * 100) / 100,
      hasHistory: false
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
      if (pTx[i] !== undefined) {
        totalTx[dst] = Math.round((totalTx[dst] + pTx[i]) * 100) / 100
      }
    }
  }
  if (curRx === 0 && totalRx.length > 0) curRx = totalRx[totalRx.length - 1]
  if (curTx === 0 && totalTx.length > 0) curTx = totalTx[totalTx.length - 1]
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
    currentRx: Math.round(curRx * 100) / 100,
    currentTx: Math.round(curTx * 100) / 100,
    peakRx: Math.round(peakRx * 100) / 100,
    peakTx: Math.round(peakTx * 100) / 100,
    hasHistory: true
  }
}


