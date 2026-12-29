/**
 * MAG-001 — Captura estacionaria de 60 segundos del magnetómetro del Moto G22 vía Phyphox + ADB.
 *
 * Uso:
 *   node scripts/mag-001-capture.mjs [--duration 60] [--port 8080] [--out docs/reports/mag-001] [--note "escritorio"]
 *
 * Requisitos previos en el Moto G22:
 *   1. Abrir Phyphox -> "Magnetómetro" (Magnetometer)
 *   2. Menú (⋮) -> "Permitir acceso remoto" (Allow remote access)
 *   3. Dejar el teléfono completamente inmóvil sobre la superficie de prueba (sin imanes cerca).
 *
 * No accede a la red institucional: usa exclusivamente `adb forward tcp:<port> tcp:8080` sobre USB local.
 */

import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';

function parseArgs(argv) {
  const opts = { duration: 60, port: 8080, outDir: '', csvPath: '', note: 'Escritorio en reposo (sin manipulación)' };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--duration' && argv[i + 1]) opts.duration = Number(argv[++i]) || 60;
    else if (a === '--port' && argv[i + 1]) opts.port = Number(argv[++i]) || 8080;
    else if (a === '--out' && argv[i + 1]) opts.outDir = argv[++i];
    else if (a === '--csv' && argv[i + 1]) opts.csvPath = argv[++i];
    else if (a === '--note' && argv[i + 1]) opts.note = argv[++i];
  }
  return opts;
}

function findAdb() {
  const candidates = [
    process.env.ADB_PATH,
    path.join(process.env.LOCALAPPDATA || '', 'JarBees', 'platform-tools', 'adb.exe'),
    path.join(process.env.LOCALAPPDATA || '', 'Android', 'Sdk', 'platform-tools', 'adb.exe'),
    'C:\\platform-tools\\adb.exe',
    'adb',
  ].filter(Boolean);
  for (const c of candidates) {
    if (c === 'adb' || existsSync(c)) return c;
  }
  throw new Error('No se encontró adb.exe. Ejecutá primero scripts/jsl-hardware-probe.ps1 -DownloadPortableAdb');
}

function adb(exe, args) {
  return execFileSync(exe, args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function stats(arr) {
  const n = arr.length;
  if (!n) return { n: 0, mean: 0, std: 0, min: 0, max: 0, ptp: 0, median: 0, p95AbsDev: 0, p99AbsDev: 0 };
  let sum = 0;
  let min = Infinity;
  let max = -Infinity;
  for (const v of arr) {
    sum += v;
    if (v < min) min = v;
    if (v > max) max = v;
  }
  const mean = sum / n;
  let sq = 0;
  const absDev = new Float64Array(n);
  for (let i = 0; i < n; i++) {
    const d = arr[i] - mean;
    sq += d * d;
    absDev[i] = Math.abs(d);
  }
  const std = Math.sqrt(sq / Math.max(1, n - 1));
  const sorted = [...arr].sort((a, b) => a - b);
  const median = n % 2 ? sorted[(n - 1) >> 1] : (sorted[n / 2 - 1] + sorted[n / 2]) / 2;
  absDev.sort();
  const p95AbsDev = absDev[Math.min(n - 1, Math.floor(0.95 * (n - 1)))];
  const p99AbsDev = absDev[Math.min(n - 1, Math.floor(0.99 * (n - 1)))];
  return { n, mean, std, min, max, ptp: max - min, median, p95AbsDev, p99AbsDev };
}

function linearDriftPerMin(times, values) {
  const n = Math.min(times.length, values.length);
  if (n < 2) return 0;
  let sumT = 0, sumY = 0;
  for (let i = 0; i < n; i++) { sumT += times[i]; sumY += values[i]; }
  const mT = sumT / n, mY = sumY / n;
  let num = 0, den = 0;
  for (let i = 0; i < n; i++) {
    const dt = times[i] - mT;
    num += dt * (values[i] - mY);
    den += dt * dt;
  }
  const slopePerSec = den > 0 ? num / den : 0;
  return slopePerSec * 60;
}

async function fetchJson(url, timeoutMs = 8000) {
  const res = await fetch(url, { signal: AbortSignal.timeout(timeoutMs) });
  if (!res.ok) throw new Error(`HTTP ${res.status} en ${url}`);
  return res.json();
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  let adbExe = null;
  let hasAdb = false;
  try {
    adbExe = findAdb();
    adb(adbExe, ['start-server']);
    const devices = adb(adbExe, ['devices']);
    hasAdb = /\bdevice\b/.test(devices.replace('List of devices attached', ''));
  } catch {
    hasAdb = false;
  }
  if (!hasAdb && !opts.csvPath) {
    throw new Error('No hay dispositivo ADB autorizado conectado.');
  }

  // Read sanitized device & battery metadata via ADB if connected
  const model = hasAdb ? adb(adbExe, ['shell', 'getprop ro.product.model']) : 'moto g22';
  const device = hasAdb ? adb(adbExe, ['shell', 'getprop ro.product.device']) : 'hawaiip';
  const androidVer = hasAdb ? adb(adbExe, ['shell', 'getprop ro.build.version.release']) : '12';
  const buildId = hasAdb ? adb(adbExe, ['shell', 'getprop ro.build.display.id']) : 'unknown';
  const batRaw = hasAdb ? adb(adbExe, ['shell', 'dumpsys battery']) : '';
  const batLevel = batRaw.match(/level:\s*(\d+)/)?.[1] || '?';
  const batTempRaw = batRaw.match(/temperature:\s*(\d+)/)?.[1];
  const batTempC = batTempRaw ? (Number(batTempRaw) / 10).toFixed(1) : '?';

  const startedUtc = new Date().toISOString();
  let title = 'Magnetometer';
  let captureTool = 'Phyphox CSV exportado vía ADB';
  const times = [];
  const bx = [];
  const by = [];
  const bz = [];
  const bmag = [];

  if (opts.csvPath) {
    const rawCsv = readFileSync(opts.csvPath, 'utf8');
    const lines = rawCsv.split(/\r?\n/).filter((l) => l.trim());
    for (let i = 1; i < lines.length; i++) {
      // Support both comma-dot CSV and semicolon-comma European CSV
      const sep = lines[i].includes(';') ? ';' : ',';
      const cols = lines[i].split(sep).map((s) => Number(s.trim().replace(/^"|"$/g, '').replace(',', '.')));
      if (cols.length < 4 || ![cols[0], cols[1], cols[2], cols[3]].every(Number.isFinite)) continue;
      const [t, x, y, z] = cols;
      const m = Number.isFinite(cols[4]) ? cols[4] : Math.sqrt(x * x + y * y + z * z);
      times.push(t);
      bx.push(x);
      by.push(y);
      bz.push(z);
      bmag.push(m);
    }
    if (times.length < 10) {
      throw new Error(`CSV inválido o con pocas muestras (n=${times.length}) en ${opts.csvPath}`);
    }
  } else {
    const baseUrl = `http://127.0.0.1:${opts.port}`;
    adb(adbExe, ['forward', `tcp:${opts.port}`, 'tcp:8080']);

    let cfg;
    try {
      cfg = await fetchJson(`${baseUrl}/config`, 4000);
    } catch (err) {
      throw new Error(
        `Phyphox no responde en ${baseUrl}. Abrí Phyphox -> Magnetómetro -> Menú (⋮) -> Permitir acceso remoto. (${err.message})`
      );
    }

    const buffers = (cfg.buffers || []).map((b) => b.name);
    title = cfg.localTitle || cfg.title || 'Desconocido';
    captureTool = `Phyphox (${title}) vía ADB forward`;
    console.log(`Conectado a Phyphox (${title}). Buffers: ${buffers.join(', ')}`);

    const tKey = buffers.find((b) => /^mag_time$|^t$|^time$/i.test(b)) || 'mag_time';
    const xKey = buffers.find((b) => /^magX$|^x$/i.test(b)) || 'magX';
    const yKey = buffers.find((b) => /^magY$|^y$/i.test(b)) || 'magY';
    const zKey = buffers.find((b) => /^magZ$|^z$/i.test(b)) || 'magZ';
    const mKey = buffers.find((b) => /^mag$|^abs$/i.test(b)) || 'mag';

    console.log(`Iniciando captura estacionaria MAG-001 (${opts.duration} s) — NO mover el teléfono...`);

    await fetchJson(`${baseUrl}/control?cmd=stop`);
    await fetchJson(`${baseUrl}/control?cmd=clear`);
    await sleep(250);
    await fetchJson(`${baseUrl}/control?cmd=start`);

    const waitMs = Math.round(opts.duration * 1000);
    const t0 = Date.now();
    while (Date.now() - t0 < waitMs) {
      const left = Math.max(0, Math.ceil((waitMs - (Date.now() - t0)) / 1000));
      process.stdout.write(`  Capturando MAG-001... restan ${String(left).padStart(2, ' ')} s\r`);
      await sleep(Math.min(1000, Math.max(50, waitMs - (Date.now() - t0))));
    }
    process.stdout.write('  Captura finalizada. Descargando buffer completo...       \n');

    await fetchJson(`${baseUrl}/control?cmd=stop`);
    await sleep(250);

    const query = `${tKey}=full&${xKey}=full&${yKey}=full&${zKey}=full&${mKey}=full`;
    const data = await fetchJson(`${baseUrl}/get?${query}`, 15000);
    const buf = data.buffer || {};

    const rawT = buf[tKey]?.buffer || [];
    const rawX = buf[xKey]?.buffer || [];
    const rawY = buf[yKey]?.buffer || [];
    const rawZ = buf[zKey]?.buffer || [];
    const rawM = buf[mKey]?.buffer || [];

    const n = Math.min(rawT.length, rawX.length, rawY.length, rawZ.length);
    if (n < 10) {
      throw new Error(`Muy pocas muestras capturadas (n=${n}). Verificá que el experimento activo en Phyphox sea Magnetómetro.`);
    }

    for (let i = 0; i < n; i++) {
      const t = Number(rawT[i]);
      const x = Number(rawX[i]);
      const y = Number(rawY[i]);
      const z = Number(rawZ[i]);
      if (![t, x, y, z].every(Number.isFinite)) continue;
      const m = Number.isFinite(Number(rawM[i])) ? Number(rawM[i]) : Math.sqrt(x * x + y * y + z * z);
      times.push(t);
      bx.push(x);
      by.push(y);
      bz.push(z);
      bmag.push(m);
    }
  }

  // Sampling interval analysis
  const dts = [];
  let gapsOver50ms = 0;
  for (let i = 1; i < times.length; i++) {
    const dt = times[i] - times[i - 1];
    if (dt > 0) {
      dts.push(dt);
      if (dt > 0.05) gapsOver50ms++;
    }
  }
  const actualDurationSec = times.at(-1) - times[0];
  const effectiveHz = actualDurationSec > 0 ? (times.length - 1) / actualDurationSec : 0;
  const dtStats = stats(dts.map((d) => d * 1000)); // ms

  const stX = stats(bx);
  const stY = stats(by);
  const stZ = stats(bz);
  const stM = stats(bmag);
  const driftM = linearDriftPerMin(times, bmag);

  // Peak spikes > 3*sigma and > 5*sigma from mean
  const spikes3 = bmag.filter((v) => Math.abs(v - stM.mean) > 3 * stM.std).length;
  const spikes5 = bmag.filter((v) => Math.abs(v - stM.mean) > 5 * stM.std).length;
  const maxAbsDev = Math.max(Math.abs(stM.max - stM.mean), Math.abs(stM.min - stM.mean));

  const summary = {
    experimentId: 'MAG-001',
    startedUtc,
    durationRequestedSec: opts.duration,
    durationMeasuredSec: Number(actualDurationSec.toFixed(3)),
    conditionNote: opts.note,
    device: {
      model,
      device,
      android: androidVer,
      buildId,
      batteryLevelPct: batLevel,
      batteryTempC: batTempC,
      captureTool,
    },
    sampling: {
      samples: times.length,
      effectiveHz: Number(effectiveHz.toFixed(2)),
      dtMeanMs: Number(dtStats.mean.toFixed(2)),
      dtStdMs: Number(dtStats.std.toFixed(2)),
      dtMinMs: Number(dtStats.min.toFixed(2)),
      dtMaxMs: Number(dtStats.max.toFixed(2)),
      gapsOver50ms,
    },
    magneticFieldUt: {
      magnitude: {
        mean: Number(stM.mean.toFixed(4)),
        median: Number(stM.median.toFixed(4)),
        std: Number(stM.std.toFixed(4)),
        min: Number(stM.min.toFixed(4)),
        max: Number(stM.max.toFixed(4)),
        peakToPeak: Number(stM.ptp.toFixed(4)),
        maxAbsDevFromMean: Number(maxAbsDev.toFixed(4)),
        p95AbsDev: Number(stM.p95AbsDev.toFixed(4)),
        p99AbsDev: Number(stM.p99AbsDev.toFixed(4)),
        linearDriftUtPerMin: Number(driftM.toFixed(4)),
        spikesOver3Sigma: spikes3,
        spikesOver5Sigma: spikes5,
      },
      bx: { mean: Number(stX.mean.toFixed(4)), std: Number(stX.std.toFixed(4)), ptp: Number(stX.ptp.toFixed(4)) },
      by: { mean: Number(stY.mean.toFixed(4)), std: Number(stY.std.toFixed(4)), ptp: Number(stY.ptp.toFixed(4)) },
      bz: { mean: Number(stZ.mean.toFixed(4)), std: Number(stZ.std.toFixed(4)), ptp: Number(stZ.ptp.toFixed(4)) },
    },
    preliminaryThresholdsUt: {
      threeSigma: Number((3 * stM.std).toFixed(4)),
      fiveSigma: Number((5 * stM.std).toFixed(4)),
      recommendedFloorAboveMaxNoise: Number(Math.max(5 * stM.std, maxAbsDev * 1.5).toFixed(4)),
    },
  };

  const md = [
    '# MAG-001 — Caracterización de ruido estacionario del magnetómetro (Moto G22)',
    '',
    `- **Fecha UTC:** ${summary.startedUtc}`,
    `- **Dispositivo:** \`${model}\` (\`${device}\`, Android ${androidVer}, build \`${buildId}\`)`,
    `- **Batería / Temperatura:** \`${batLevel} %\` · \`${batTempC} °C\``,
    `- **Herramienta:** ${summary.device.captureTool}`,
    `- **Condición:** ${opts.note}`,
    '',
    '## 1. Frecuencia efectiva y estabilidad temporal',
    '',
    '| Métrica | Valor medido |',
    '|---|---:|',
    `| Muestras válidas | ${summary.sampling.samples} |`,
    `| Duración efectiva | ${summary.sampling.durationMeasuredSec ?? summary.durationMeasuredSec} s |`,
    `| Frecuencia efectiva ($f_s$) | **${summary.sampling.effectiveHz} Hz** |`,
    `| Intervalo $\\Delta t$ medio ± $\\sigma$ | ${summary.sampling.dtMeanMs} ± ${summary.sampling.dtStdMs} ms |`,
    `| $\\Delta t$ mínimo / máximo | ${summary.sampling.dtMinMs} ms / ${summary.sampling.dtMaxMs} ms |`,
    `| Saltos $> 50\\,\\text{ms}$ | ${summary.sampling.gapsOver50ms} |`,
    '',
    '## 2. Campo magnético en reposo ($\\mu\\text{T}$)',
    '',
    '| Componente | Media ($\\mu\\text{T}$) | Desv. estándar $\\sigma$ ($\\mu\\text{T}$) | Pico a pico ($\\mu\\text{T}$) |',
    '|---|---:|---:|---:|',
    `| **Magnitud $|\\vec{B}|$** | **${summary.magneticFieldUt.magnitude.mean}** | **${summary.magneticFieldUt.magnitude.std}** | **${summary.magneticFieldUt.magnitude.peakToPeak}** |`,
    `| $B_x$ | ${summary.magneticFieldUt.bx.mean} | ${summary.magneticFieldUt.bx.std} | ${summary.magneticFieldUt.bx.ptp} |`,
    `| $B_y$ | ${summary.magneticFieldUt.by.mean} | ${summary.magneticFieldUt.by.std} | ${summary.magneticFieldUt.by.ptp} |`,
    `| $B_z$ | ${summary.magneticFieldUt.bz.mean} | ${summary.magneticFieldUt.bz.std} | ${summary.magneticFieldUt.bz.ptp} |`,
    '',
    '### Estabilidad, deriva y picos ambientales ($|\\vec{B}|$)',
    `- **Rango observado:** \`${summary.magneticFieldUt.magnitude.min}\` a \`${summary.magneticFieldUt.magnitude.max} µT\` (mediana \`${summary.magneticFieldUt.magnitude.median} µT\`)`,
    `- **Desviación máxima absoluta respecto a la media:** \`${summary.magneticFieldUt.magnitude.maxAbsDevFromMean} µT\``,
    `- **Percentiles $|\\Delta B|$:** P95 = \`${summary.magneticFieldUt.magnitude.p95AbsDev} µT\` · P99 = \`${summary.magneticFieldUt.magnitude.p99AbsDev} µT\``,
    `- **Deriva lineal estimada:** \`${summary.magneticFieldUt.magnitude.linearDriftUtPerMin} µT/min\``,
    `- **Picos sobre $3\\sigma$ / $5\\sigma$:** \`${summary.magneticFieldUt.magnitude.spikesOver3Sigma}\` / \`${summary.magneticFieldUt.magnitude.spikesOver5Sigma}\` muestras`,
    '',
    '## 3. Umbrales preliminares de detección (solo para esta posición/entorno)',
    '',
    `- **$3\\sigma$:** \`${summary.preliminaryThresholdsUt.threeSigma} µT\``,
    `- **$5\\sigma$:** \`${summary.preliminaryThresholdsUt.fiveSigma} µT\``,
    `- **Piso conservador sugerido ($\\max(5\\sigma, 1.5 \\times \\text{máx. ruido})$):** **\`${summary.preliminaryThresholdsUt.recommendedFloorAboveMaxNoise} µT\`**`,
    '',
    '> *Nota:* estos valores corresponden a un entorno estacionario interior específico y no sustituyen la calibración rotacional (`MAG-002`) ni la curva empírica de alcance (`MAG-003`).',
    '',
  ].join('\n');

  if (opts.outDir) {
    mkdirSync(opts.outDir, { recursive: true });
    const stamp = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
    const csvLines = ['time_s,bx_uT,by_uT,bz_uT,bmag_uT'];
    for (let i = 0; i < times.length; i++) {
      csvLines.push(`${times[i].toFixed(6)},${bx[i].toFixed(5)},${by[i].toFixed(5)},${bz[i].toFixed(5)},${bmag[i].toFixed(5)}`);
    }
    const csvPath = path.join(opts.outDir, `mag-001-${stamp}.csv`);
    const jsonPath = path.join(opts.outDir, `mag-001-${stamp}.json`);
    const mdPath = path.join(opts.outDir, `mag-001-${stamp}.md`);
    writeFileSync(csvPath, csvLines.join('\n') + '\n', 'utf8');
    writeFileSync(jsonPath, JSON.stringify(summary, null, 2) + '\n', 'utf8');
    writeFileSync(mdPath, md, 'utf8');
    console.log(`Archivos guardados:\n  ${mdPath}\n  ${jsonPath}\n  ${csvPath}`);
  }

  console.log('\n' + md);
}

main().catch((err) => {
  console.error('Error MAG-001:', err.message);
  process.exit(1);
});
