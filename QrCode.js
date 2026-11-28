.pragma library

// Minimal standards-compliant ISO/IEC 18004 QR Code encoder (Byte mode, ECC Level L, Versions 1..10)
// Produces a 2D boolean matrix (true = dark module) that phones can scan directly.

var _EXP = new Array(512)
var _LOG = new Array(256)
;(function initGalois() {
  var x = 1
  for (var i = 0; i < 255; i++) {
    _EXP[i] = x
    _LOG[x] = i
    x <<= 1
    if (x & 0x100) x ^= 0x11d
  }
  for (var j = 255; j < 512; j++) _EXP[j] = _EXP[j - 255]
})()

function _gfMul(a, b) {
  if (a === 0 || b === 0) return 0
  return _EXP[_LOG[a] + _LOG[b]]
}

function _rsGenerator(ecLen) {
  var poly = [1]
  for (var i = 0; i < ecLen; i++) {
    var next = new Array(poly.length + 1)
    for (var z = 0; z < next.length; z++) next[z] = 0
    for (var j = 0; j < poly.length; j++) {
      next[j] ^= poly[j]
      next[j + 1] ^= _gfMul(poly[j], _EXP[i])
    }
    poly = next
  }
  return poly
}

function _rsEncode(data, ecLen) {
  var gen = _rsGenerator(ecLen)
  var res = new Array(ecLen)
  for (var z = 0; z < ecLen; z++) res[z] = 0
  for (var i = 0; i < data.length; i++) {
    var factor = data[i] ^ res.shift()
    res.push(0)
    if (factor !== 0) {
      for (var j = 0; j < ecLen; j++) {
        res[j] ^= _gfMul(gen[j + 1], factor)
      }
    }
  }
  return res
}

// Level L parameters for Versions 1..10:
// [totalCodewords, ecPerBlock, numBlocksGroup1, dataPerBlockG1, numBlocksGroup2, dataPerBlockG2, alignCoords]
var _VERSIONS_L = [
  null,
  [26,  7,  1, 19, 0,  0, []],
  [44,  10, 1, 34, 0,  0, [6, 18]],
  [70,  15, 1, 55, 0,  0, [6, 22]],
  [100, 20, 1, 80, 0,  0, [6, 26]],
  [134, 26, 1, 108, 0, 0, [6, 30]],
  [172, 18, 2, 68, 0,  0, [6, 34]],
  [196, 20, 2, 78, 0,  0, [6, 22, 38]],
  [242, 24, 2, 97, 0,  0, [6, 24, 42]],
  [292, 30, 2, 116, 0, 0, [6, 26, 46]],
  [346, 18, 2, 68, 2, 69, [6, 28, 50]]
]

function _toUtf8Bytes(str) {
  var s = String(str || "")
  var out = []
  for (var i = 0; i < s.length; i++) {
    var cp = s.charCodeAt(i)
    if (cp < 0x80) {
      out.push(cp)
    } else if (cp < 0x800) {
      out.push(0xc0 | (cp >> 6), 0x80 | (cp & 0x3f))
    } else {
      out.push(0xe0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f))
    }
  }
  return out
}

function _formatBitsL(mask) {
  // ECC Level L = 01
  var data = (1 << 3) | (mask & 7)
  var rem = data
  for (var i = 0; i < 10; i++) rem = (rem << 1) ^ ((rem >> 9) * 0x537)
  return ((data << 10) | rem) ^ 0x5412
}

function _versionBits(ver) {
  var rem = ver
  for (var i = 0; i < 12; i++) rem = (rem << 1) ^ ((rem >> 11) * 0x1f25)
  return (ver << 12) | rem
}

function encode(text) {
  var bytes = _toUtf8Bytes(text)
  var ver = 0
  for (var v = 1; v < _VERSIONS_L.length; v++) {
    var spec = _VERSIONS_L[v]
    var capBytes = spec[2] * spec[3] + spec[4] * spec[5]
    var countBits = v < 10 ? 8 : 16
    var totalBitsNeeded = 4 + countBits + bytes.length * 8
    if (Math.ceil(totalBitsNeeded / 8) <= capBytes) {
      ver = v
      break
    }
  }
  if (ver === 0) {
    // Truncate safely to Version 10 capacity if extraordinarily long
    ver = 10
    bytes = bytes.slice(0, 270)
  }

  var sp = _VERSIONS_L[ver]
  var ecPerBlock = sp[1]
  var g1Blocks = sp[2], g1Data = sp[3]
  var g2Blocks = sp[4], g2Data = sp[5]
  var totalDataCw = g1Blocks * g1Data + g2Blocks * g2Data

  // Build bit buffer
  var bits = []
  function pushBits(val, len) {
    for (var b = len - 1; b >= 0; b--) bits.push((val >> b) & 1)
  }
  pushBits(0x4, 4) // Byte mode
  pushBits(bytes.length, ver < 10 ? 8 : 16)
  for (var bi = 0; bi < bytes.length; bi++) pushBits(bytes[bi], 8)
  // Terminator + byte alignment
  var maxBits = totalDataCw * 8
  for (var t = 0; t < 4 && bits.length < maxBits; t++) bits.push(0)
  while (bits.length % 8 !== 0) bits.push(0)

  var dataCw = []
  for (var ci = 0; ci < bits.length; ci += 8) {
    var byteVal = 0
    for (var k = 0; k < 8; k++) byteVal = (byteVal << 1) | bits[ci + k]
    dataCw.push(byteVal)
  }
  var padBytes = [0xec, 0x11]
  var padIdx = 0
  while (dataCw.length < totalDataCw) {
    dataCw.push(padBytes[padIdx & 1])
    padIdx++
  }

  // Split into blocks and compute RS ECC
  var dataBlocks = []
  var ecBlocks = []
  var offset = 0
  for (var b1 = 0; b1 < g1Blocks; b1++) {
    var blk1 = dataCw.slice(offset, offset + g1Data)
    offset += g1Data
    dataBlocks.push(blk1)
    ecBlocks.push(_rsEncode(blk1, ecPerBlock))
  }
  for (var b2 = 0; b2 < g2Blocks; b2++) {
    var blk2 = dataCw.slice(offset, offset + g2Data)
    offset += g2Data
    dataBlocks.push(blk2)
    ecBlocks.push(_rsEncode(blk2, ecPerBlock))
  }

  // Interleave codewords
  var finalCw = []
  var maxDataLen = Math.max(g1Data, g2Data)
  for (var di = 0; di < maxDataLen; di++) {
    for (var bn = 0; bn < dataBlocks.length; bn++) {
      if (di < dataBlocks[bn].length) finalCw.push(dataBlocks[bn][di])
    }
  }
  for (var ei = 0; ei < ecPerBlock; ei++) {
    for (var ebn = 0; ebn < ecBlocks.length; ebn++) {
      finalCw.push(ecBlocks[ebn][ei])
    }
  }

  var size = ver * 4 + 17
  var modules = []
  var isFunc = []
  for (var r = 0; r < size; r++) {
    var mr = new Array(size)
    var fr = new Array(size)
    for (var c = 0; c < size; c++) { mr[c] = false; fr[c] = false }
    modules.push(mr)
    isFunc.push(fr)
  }

  function setFunc(row, col, dark) {
    if (row >= 0 && row < size && col >= 0 && col < size) {
      modules[row][col] = !!dark
      isFunc[row][col] = true
    }
  }

  function drawFinder(cy, cx) {
    for (var dy = -4; dy <= 4; dy++) {
      for (var dx = -4; dx <= 4; dx++) {
        var dist = Math.max(Math.abs(dx), Math.abs(dy))
        setFunc(cy + dy, cx + dx, dist !== 2 && dist !== 4)
      }
    }
  }
  drawFinder(3, 3)
  drawFinder(3, size - 4)
  drawFinder(size - 4, 3)

  // Timing patterns
  for (var i = 0; i < size; i++) {
    if (!isFunc[6][i]) setFunc(6, i, i % 2 === 0)
    if (!isFunc[i][6]) setFunc(i, 6, i % 2 === 0)
  }

  // Alignment patterns
  var aligns = sp[6]
  for (var ai = 0; ai < aligns.length; ai++) {
    for (var aj = 0; aj < aligns.length; aj++) {
      var ay = aligns[ai], ax = aligns[aj]
      if (isFunc[ay][ax]) continue
      for (var ady = -2; ady <= 2; ady++) {
        for (var adx = -2; adx <= 2; adx++) {
          setFunc(ay + ady, ax + adx, Math.max(Math.abs(adx), Math.abs(ady)) !== 1)
        }
      }
    }
  }

  // Reserve format info & dark module
  setFunc(size - 8, 8, true)
  for (var fi = 0; fi < 9; fi++) {
    if (fi !== 6) {
      setFunc(8, fi, false)
      setFunc(fi, 8, false)
    }
  }
  for (var fj = 0; fj < 8; fj++) {
    setFunc(8, size - 1 - fj, false)
    setFunc(size - 1 - fj, 8, false)
  }

  // Version info for >= 7
  if (ver >= 7) {
    var vbits = _versionBits(ver)
    for (var vi = 0; vi < 18; vi++) {
      var bit = ((vbits >> vi) & 1) !== 0
      var vr = Math.floor(vi / 3)
      var vc = size - 11 + (vi % 3)
      setFunc(vr, vc, bit)
      setFunc(vc, vr, bit)
    }
  }

  // Place data bits (mask 0: (r + c) % 2 === 0)
  var mask = 0
  var bitPos = 0
  var totalBits = finalCw.length * 8
  for (var right = size - 1; right >= 1; right -= 2) {
    if (right === 6) right = 5
    for (var vert = 0; vert < size; vert++) {
      for (var j = 0; j < 2; j++) {
        var col = right - j
        var upward = ((right + 1) & 2) === 0
        var row = upward ? (size - 1 - vert) : vert
        if (!isFunc[row][col]) {
          var dark = false
          if (bitPos < totalBits) {
            dark = ((finalCw[bitPos >> 3] >> (7 - (bitPos & 7))) & 1) !== 0
            bitPos++
          }
          if (((row + col) % 2) === 0) dark = !dark
          modules[row][col] = dark
        }
      }
    }
  }

  // Write format info for ECC L + mask 0
  var fbits = _formatBitsL(mask)
  for (var f1 = 0; f1 <= 5; f1++) modules[8][f1] = ((fbits >> f1) & 1) !== 0
  modules[8][7] = ((fbits >> 6) & 1) !== 0
  modules[8][8] = ((fbits >> 7) & 1) !== 0
  modules[7][8] = ((fbits >> 8) & 1) !== 0
  for (var f2 = 9; f2 < 15; f2++) modules[14 - f2][8] = ((fbits >> f2) & 1) !== 0
  for (var f3 = 0; f3 < 8; f3++) modules[size - 1 - f3][8] = ((fbits >> f3) & 1) !== 0
  for (var f4 = 8; f4 < 15; f4++) modules[8][size - 15 + f4] = ((fbits >> f4) & 1) !== 0
  modules[size - 8][8] = true

  return { size: size, modules: modules }
}

function escapeWifiField(val) {
  return String(val || "").replace(/([\\;,:"])/g, "\\$1")
}

function buildWifiUri(ssid, password, security, hidden) {
  var sec = String(security || "WPA")
  var t = "WPA"
  if (/open|none/i.test(sec) && !password) t = "nopass"
  else if (/wep/i.test(sec)) t = "WEP"
  return "WIFI:T:" + t + ";S:" + escapeWifiField(ssid) + ";P:" + escapeWifiField(password) + ";H:" + (hidden ? "true" : "false") + ";;"
}
