// Run with: node tests/model.test.js
const assert = require("node:assert")
const Model = require("../Model.js")

// ---- /proc/stat -----------------------------------------------------------

const stat = Model.parseCpu(`
cpu  100 0 50 300 10 5 5 0 0 0
cpu0 10 0 5 30 1 1 1 0 0 0
cpu1 20 0 10 60 2 1 1 0 0 0
intr 12345
ctxt 6789
`)

assert.strictEqual(stat.total.total, 470)
assert.strictEqual(stat.total.idle, 310)
assert.strictEqual(stat.cores.length, 2)
assert.strictEqual(stat.cores[0].total, 48)
assert.strictEqual(stat.cores[1].total, 94)

assert.strictEqual(Model.cpuUsage(null, stat.total), 0)
assert.strictEqual(Model.cpuUsage(stat.total, stat.total), 0)

// 100 more ticks pass, 25 of them idle: 75% busy.
const busy = Model.cpuUsage(
  { total: 100, idle: 50 },
  { total: 200, idle: 75 }
)
assert.strictEqual(busy, 75)

assert.deepStrictEqual(
  Model.coreUsage({ cores: [{ total: 100, idle: 50 }, { total: 100, idle: 90 }] },
                  { cores: [{ total: 200, idle: 75 }, { total: 200, idle: 100 }] }),
  [75, 90]
)

// Malformed and empty input never throws.
assert.deepStrictEqual(Model.parseCpu(""), { total: null, cores: [] })
assert.deepStrictEqual(Model.parseCpu("cpu\ncpu0 x y"), { total: null, cores: [] })

// ---- /proc/meminfo --------------------------------------------------------

const mem = Model.parseMemory(`
MemTotal:       16384000 kB
MemFree:         4096000 kB
MemAvailable:   10240000 kB
Buffers:          512000 kB
Cached:          6144000 kB
SReclaimable:     256000 kB
Shmem:            128000 kB
`)

assert.strictEqual(mem.total, 16384000 * 1024)
assert.strictEqual(mem.free, 4096000 * 1024)
assert.strictEqual(mem.used, (16384000 - 10240000) * 1024)
assert.strictEqual(mem.cached, (10240000 - 4096000) * 1024)
assert.strictEqual(Model.percent(mem.used, mem.total), 38)

// Missing MemAvailable falls back to free + buffers + cached.
const fallback = Model.parseMemory("MemTotal: 100 kB\nMemFree: 20 kB\nBuffers: 10 kB\nCached: 30 kB\n")
assert.strictEqual(fallback.available, 60 * 1024)
assert.strictEqual(fallback.used, 40 * 1024)

assert.strictEqual(Model.parseMemory("").total, 0)

// ---- df -------------------------------------------------------------------

const disks = Model.parseDisks(`
Filesystem           1-blocks        Used    Available Capacity Mounted on
/dev/mapper/root 998037782528 58062168064 939301085184       6% /
/dev/mapper/root 998037782528 58062168064 939301085184       6% /home
/dev/nvme1n1p1     2143281152   529682432   1613598720      25% /boot
`)

assert.strictEqual(disks.length, 2)
assert.strictEqual(disks[0].mount, "/")
assert.strictEqual(disks[0].percent, 6)
assert.strictEqual(disks[1].mount, "/boot")
assert.strictEqual(Model.rootDisk(disks).mount, "/")
assert.strictEqual(Model.rootDisk([]), null)

assert.deepStrictEqual(Model.parseDisks("Filesystem 1-blocks Used Available Capacity Mounted on\n"), [])

// ---- byte formatting ------------------------------------------------------

assert.deepStrictEqual(Model.byteParts(512), { value: 1, unit: "KB", decimals: 0 })
assert.deepStrictEqual(Model.byteParts(505 * 1024 * 1024), { value: 505, unit: "MB", decimals: 0 })
assert.deepStrictEqual(Model.byteParts(16 * 1024 ** 3), { value: 16, unit: "GB", decimals: 1 })
assert.deepStrictEqual(Model.byteParts(998 * 1024 ** 3), { value: 998, unit: "GB", decimals: 0 })
assert.deepStrictEqual(Model.byteParts(2 * 1024 ** 4), { value: 2, unit: "TB", decimals: 1 })

console.log("model tests passed")
