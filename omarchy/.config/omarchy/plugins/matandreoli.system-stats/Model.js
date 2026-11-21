// Parsing helpers for the system metrics the widget reads from the machine.
// Kept free of QML so they can be exercised with plain Node (tests/model.test.js).
//
// Inputs are local kernel files, never network text, and every value is
// range-checked before it reaches a Text item.

function clamp(value, min, max) {
  var n = Number(value)
  if (!isFinite(n)) return min
  return Math.max(min, Math.min(max, n))
}

function percent(part, total) {
  var t = Number(total)
  if (!isFinite(t) || t <= 0) return 0
  return clamp(Math.round((Number(part) / t) * 100), 0, 100)
}

// /proc/stat's cpu lines: user nice system idle iowait irq softirq steal
// (guest times are already folded into user/nice, so they are left out).
function parseCpu(text) {
  var total = null
  var cores = []
  var lines = String(text || "").split("\n")

  for (var i = 0; i < lines.length; i++) {
    var match = /^(cpu\d*)\s+(.+)$/.exec(lines[i].replace(/^\s+|\s+$/g, ""))
    if (!match) continue

    var fields = match[2].replace(/\s+/g, " ").split(" ")
    if (fields.length < 4) continue

    var ticks = []
    for (var j = 0; j < 8; j++) ticks.push(Number(fields[j]) || 0)

    var sample = { total: 0, idle: ticks[3] + ticks[4] }
    for (var k = 0; k < ticks.length; k++) sample.total += ticks[k]
    if (sample.total <= 0) continue

    if (match[1] === "cpu") total = sample
    else cores.push(sample)
  }

  return { total: total, cores: cores }
}

// Usage between two samples, as the busy share of the ticks that passed.
function cpuUsage(previous, current) {
  if (!previous || !current) return 0
  var totalDelta = current.total - previous.total
  var idleDelta = current.idle - previous.idle
  if (!(totalDelta > 0)) return 0
  return clamp(Math.round((1 - idleDelta / totalDelta) * 100), 0, 100)
}

function coreUsage(previous, current) {
  var previousCores = previous && previous.cores ? previous.cores : []
  var currentCores = current && current.cores ? current.cores : []
  var count = Math.max(previousCores.length, currentCores.length)
  var out = []

  for (var i = 0; i < count; i++)
    out.push(cpuUsage(previousCores[i], currentCores[i]))

  return out
}

// /proc/meminfo, in bytes. `used` follows the kernel's MemAvailable estimate,
// so used + cached + free adds back up to MemTotal for the card's bar.
function parseMemory(text) {
  var values = {}
  var pattern = /^(MemTotal|MemFree|MemAvailable|Buffers|Cached|SReclaimable|Shmem):\s+(\d+)\s*kB/gm
  var match

  while ((match = pattern.exec(String(text || ""))) !== null)
    values[match[1]] = Number(match[2]) * 1024

  var total = values.MemTotal || 0
  if (total <= 0) return { total: 0, used: 0, cached: 0, free: 0, available: 0 }

  var free = clamp(values.MemFree || 0, 0, total)
  var available = values.MemAvailable !== undefined
    ? clamp(values.MemAvailable, 0, total)
    : clamp(free + (values.Buffers || 0) + (values.Cached || 0), 0, total)
  var used = Math.max(0, total - available)
  var cached = Math.max(0, available - free)

  return { total: total, used: used, cached: cached, free: free, available: available }
}

// `df -B1 -P` rows. The same device can be mounted several times (/ and /home
// on one subvolume, for instance); only its first mount is kept so the card
// does not repeat one filesystem.
function parseDisks(text) {
  var disks = []
  var seen = {}
  var lines = String(text || "").split("\n")

  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].replace(/^\s+|\s+$/g, "")
    if (line === "" || /^Filesystem\s/.test(line)) continue

    var fields = line.split(/\s+/)
    if (fields.length < 6) continue

    var source = fields[0]
    if (source.charAt(0) !== "/") continue
    if (seen[source]) continue

    var total = Number(fields[1])
    if (!isFinite(total) || total <= 0) continue

    seen[source] = true
    var used = clamp(Number(fields[2]) || 0, 0, total)
    var mount = fields.slice(5).join(" ")

    disks.push({
      source: source,
      mount: mount,
      total: total,
      used: used,
      available: clamp(Number(fields[3]) || 0, 0, total),
      percent: percent(used, total)
    })
  }

  disks.sort(function(a, b) {
    if (a.mount === "/") return -1
    if (b.mount === "/") return 1
    return a.mount < b.mount ? -1 : (a.mount > b.mount ? 1 : 0)
  })

  return disks
}

function rootDisk(disks) {
  var list = disks || []
  for (var i = 0; i < list.length; i++)
    if (list[i].mount === "/") return list[i]
  return list.length > 0 ? list[0] : null
}

// A size split into an amount, a unit and a sensible precision. The caller
// formats the amount through Commons.I18n.formatNumber so it follows the
// active language's decimal separator.
function byteParts(bytes) {
  var value = Math.max(0, Number(bytes) || 0) / 1024
  var units = ["KB", "MB", "GB", "TB", "PB"]
  var index = 0

  while (value >= 1024 && index < units.length - 1) {
    value /= 1024
    index++
  }

  var decimals = value >= 100 ? 0 : (index === 0 ? 0 : 1)
  var factor = decimals > 0 ? 10 : 1
  value = Math.round(value * factor) / factor

  return { value: value, unit: units[index], decimals: decimals }
}

if (typeof module !== "undefined") {
  module.exports = {
    clamp: clamp,
    percent: percent,
    parseCpu: parseCpu,
    cpuUsage: cpuUsage,
    coreUsage: coreUsage,
    parseMemory: parseMemory,
    parseDisks: parseDisks,
    rootDisk: rootDisk,
    byteParts: byteParts
  }
}
