<#
.SYNOPSIS
  JSL Hardware Probe — Inventario pasivo y sanitizado por ADB para Moto G22 (JarBees Mobile Observatory).

.DESCRIPTION
  Ejecuta únicamente consultas pasivas de solo lectura sobre un dispositivo Android conectado por USB
  (sin privilegios de administrador, sin instalar drivers, sin modificar firmware, sin activar cámara,
  micrófono ni GPS, y sin escanear redes Wi-Fi). Sanitiza automáticamente números de serie, MAC, IP,
  SSID/BSSID, IMEI/IMSI, identificadores de celda y coordenadas antes de mostrar o guardar el informe.

.PARAMETER AdbPath
  Ruta opcional a adb.exe. Si se omite, se busca en PATH y rutas portables de usuario.

.PARAMETER DownloadPortableAdb
  Si no se encuentra adb.exe, descarga el ZIP oficial portable de Android Platform-Tools en una carpeta
  de usuario (%LOCALAPPDATA%\JarBees\platform-tools) sin permisos de administrador.

.PARAMETER OutputDir
  Directorio donde guardar el informe sanitizado (.md y .json). Si se omite, solo imprime en consola.

.PARAMETER Serial
  Número de serie ADB opcional cuando hay más de un dispositivo conectado.
#>
[CmdletBinding()]
param(
  [string]$AdbPath = '',
  [switch]$DownloadPortableAdb,
  [string]$OutputDir = '',
  [string]$Serial = ''
)

$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$script:KnownSerials = New-Object System.Collections.Generic.List[string]

function Add-KnownSerial {
  param([string]$Value)
  if (-not [string]::IsNullOrWhiteSpace($Value) -and $Value.Trim().Length -ge 6) {
    $v = $Value.Trim()
    if (-not $script:KnownSerials.Contains($v)) {
      $script:KnownSerials.Add($v) | Out-Null
    }
  }
}

function Protect-SensitiveText {
  param([string]$Text)
  if ([string]::IsNullOrEmpty($Text)) { return '' }
  $out = $Text

  foreach ($s in $script:KnownSerials) {
    $out = $out -replace [regex]::Escape($s), '[REDACTED-SERIAL]'
  }

  # Serial / IMEI / IMSI / ICCID / Subscriber / Phone keys
  $out = [regex]::Replace($out, '(?im)\b(ro\.(?:boot\.)?serialno|serial(?:no)?|imei|meid|imsi|iccid|subscriberId|line1Number)\b(\s*[:=]\s*)([^\r\n,;\}\]]+)', '$1$2[REDACTED-ID]')
  # Wi-Fi SSID / BSSID
  $out = [regex]::Replace($out, '(?im)\b(SSID|BSSID|mWifiSsid|currentSsid|networkName)\b(\s*[:=]\s*)([^\r\n,;\}\]]+)', '$1$2[REDACTED-WIFI]')
  # Cell identifiers
  $out = [regex]::Replace($out, '(?im)\b(mCi|mCid|mTac|mLac|mPci|mEarfcn|mMcc|mMnc|mAlphaLong|mAlphaShort|mOperatorAlphaLong|mOperatorNumeric)\b(\s*[:=]\s*)([^\r\n,;\}\]\s]+)', '$1$2[REDACTED-CELL]')
  # Coordinates (lat/lon)
  $out = [regex]::Replace($out, '(?im)\b(lat(?:itude)?|lon(?:gitude)?|mLatitude|mLongitude)\b(\s*[:=]\s*)-?\d{1,3}\.\d+', '$1$2[REDACTED-COORD]')
  $out = [regex]::Replace($out, '-?\d{1,2}\.\d{5,}\s*,\s*-?\d{1,3}\.\d{5,}', '[REDACTED-COORD]')
  # MAC addresses
  $out = [regex]::Replace($out, '\b(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}\b', '[REDACTED-MAC]')
  # Email addresses
  $out = [regex]::Replace($out, '\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b', '[REDACTED-EMAIL]')
  # USB InstanceId serial suffix (e.g. USB\VID_22B8&PID_2E76\ZY22...)
  $out = [regex]::Replace($out, '(?i)(USB\\VID_[0-9A-F]{4}&PID_[0-9A-F]{4}(?:&MI_[0-9A-F]{2})?\\)([A-Z0-9_-]{6,})', '$1[REDACTED-SERIAL]')
  # Private / public IPv4 addresses (leave version numbers alone when preceded by v/version)
  $out = [regex]::Replace($out, '(?<!v)(?<!version\s)\b(?:(?:10|172\.(?:1[6-9]|2\d|3[01])|192\.168)\.\d{1,3}\.\d{1,3})\b', '[REDACTED-IP]')

  return $out
}

function Resolve-AdbExecutable {
  param([string]$ExplicitPath, [switch]$AllowDownload)

  if ($ExplicitPath -and (Test-Path -LiteralPath $ExplicitPath)) {
    return (Resolve-Path -LiteralPath $ExplicitPath).Path
  }

  $cmd = Get-Command adb -ErrorAction SilentlyContinue
  if ($cmd -and $cmd.Source) {
    return $cmd.Source
  }

  $candidates = @(
    (Join-Path $PSScriptRoot '..\tools\platform-tools\adb.exe'),
    (Join-Path $env:LOCALAPPDATA 'JarBees\platform-tools\adb.exe'),
    (Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'),
    (Join-Path $env:USERPROFILE 'platform-tools\adb.exe'),
    'C:\platform-tools\adb.exe'
  )

  foreach ($c in $candidates) {
    if ($c -and (Test-Path -LiteralPath $c)) {
      return (Resolve-Path -LiteralPath $c).Path
    }
  }

  if ($AllowDownload) {
    $destBase = Join-Path $env:LOCALAPPDATA 'JarBees'
    $zipPath = Join-Path $destBase 'platform-tools-latest-windows.zip'
    $adbTarget = Join-Path $destBase 'platform-tools\adb.exe'
    try {
      New-Item -ItemType Directory -Path $destBase -Force | Out-Null
      Write-Host 'Descargando Android Platform-Tools portable (sin permisos de administrador)...'
      [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
      Invoke-WebRequest -Uri 'https://dl.google.com/android/repository/platform-tools-latest-windows.zip' -OutFile $zipPath -UseBasicParsing
      Expand-Archive -Path $zipPath -DestinationPath $destBase -Force
      Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
      if (Test-Path -LiteralPath $adbTarget) {
        return $adbTarget
      }
    } catch {
      Write-Warning "No se pudo descargar platform-tools portable: $($_.Exception.Message)"
    }
  }

  return $null
}

function Invoke-Adb {
  param([string]$Exe, [string[]]$Arguments, [string]$TargetSerial = '')
  $fullArgs = @()
  if ($TargetSerial) { $fullArgs += @('-s', $TargetSerial) }
  if ($Arguments) { $fullArgs += $Arguments }
  $prevPref = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $raw = & $Exe @fullArgs 2>&1
  $ErrorActionPreference = $prevPref
  $lines = foreach ($item in $raw) {
    if ($item -is [System.Management.Automation.ErrorRecord]) {
      $item.Exception.Message
    } else {
      [string]$item
    }
  }
  return (($lines -join "`n").Trim())
}

function Invoke-AdbShell {
  param([string]$Exe, [string]$Command, [string]$TargetSerial = '')
  return (Invoke-Adb -Exe $Exe -Arguments @('shell', $Command) -TargetSerial $TargetSerial)
}

$timestampUtc = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
$report = [ordered]@{
  timestampUtc = $timestampUtc
  probeVersion = '1.0.0'
  mode = 'passive-read-only'
  host = [ordered]@{
    os = [System.Environment]::OSVersion.VersionString
    psVersion = $PSVersionTable.PSVersion.ToString()
    adbPath = $null
    adbVersion = $null
    usbDevices = @()
  }
  connection = [ordered]@{
    status = 'unknown'
    rawDevicesSummary = ''
  }
  device = [ordered]@{}
  sensors = [ordered]@{
    count = 0
    checklist = [ordered]@{}
    list = @()
  }
  battery = [ordered]@{}
  storage = [ordered]@{
    volumes = ''
    df = ''
    microSdDetected = $false
  }
  features = [ordered]@{}
  radio = [ordered]@{
    modem = [ordered]@{}
    wifi = [ordered]@{}
    fm = [ordered]@{}
    gnss = [ordered]@{}
    iqAndDiagDevices = ''
  }
}

# 1. Host USB PnP passive check (present USB devices only, no admin required)
try {
  $pnp = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object {
    $_.InstanceId -match '^USB\\' -and (
      $_.FriendlyName -match '\b(Moto|Motorola|ADB|Android|MediaTek|MTP|G22)\b' -or
      $_.InstanceId -match 'VID_22B8|VID_0E8D|VID_18D1'
    )
  }
  foreach ($d in $pnp) {
    $report.host.usbDevices += [ordered]@{
      status = $d.Status
      class = $d.Class
      friendlyName = Protect-SensitiveText $d.FriendlyName
      instanceId = Protect-SensitiveText $d.InstanceId
    }
  }
} catch {
  # Ignore if Get-PnpDevice is restricted
}

# 2. Resolve ADB
$adb = Resolve-AdbExecutable -ExplicitPath $AdbPath -AllowDownload:$DownloadPortableAdb
if (-not $adb) {
  $report.host.adbPath = $null
  $report.connection.status = 'adb-missing'
} else {
  $report.host.adbPath = $adb
  $report.host.adbVersion = ((Invoke-Adb -Exe $adb -Arguments @('version')) -split "`r?`n" | Select-Object -First 2) -join ' | '

  # Ensure daemon is warm before querying devices, and wait briefly if state is 'authorizing'
  Invoke-Adb -Exe $adb -Arguments @('start-server') | Out-Null
  $parsedDevices = @()
  $deviceLines = @()
  $hasPnpAdb = (@($report.host.usbDevices | Where-Object { $_.friendlyName -match 'ADB' })).Count -gt 0

  for ($attempt = 0; $attempt -lt 6; $attempt++) {
    $rawDevices = Invoke-Adb -Exe $adb -Arguments @('devices', '-l')
    $deviceLines = @($rawDevices -split "`r?`n" | Where-Object { $_ -and $_ -notmatch '^List of devices' -and $_ -notmatch '^\*' })

    $parsedDevices = @()
    foreach ($line in $deviceLines) {
      if ($line -match '^(\S+)\s+(device|authorizing|unauthorized|offline|recovery|sideload)\b(.*)$') {
        $ser = $Matches[1]
        Add-KnownSerial $ser
        $parsedDevices += [ordered]@{
          serial = $ser
          state = $Matches[2]
          meta = $Matches[3].Trim()
        }
      }
    }

    if ($parsedDevices.Count -eq 0 -and $hasPnpAdb -and $attempt -eq 0) {
      Invoke-Adb -Exe $adb -Arguments @('kill-server') | Out-Null
      Start-Sleep -Milliseconds 600
      Invoke-Adb -Exe $adb -Arguments @('start-server') | Out-Null
      Start-Sleep -Milliseconds 600
      continue
    }
    if (($parsedDevices | Where-Object { $_.state -eq 'authorizing' }).Count -gt 0) {
      Start-Sleep -Milliseconds 700
      continue
    }
    break
  }

  $report.connection.rawDevicesSummary = Protect-SensitiveText ($deviceLines -join "`n")

  if ($parsedDevices.Count -eq 0) {
    $report.connection.status = 'no-device'
  } else {
    $chosen = if ($Serial) {
      $parsedDevices | Where-Object { $_.serial -eq $Serial } | Select-Object -First 1
    } else {
      $parsedDevices | Where-Object { $_.state -eq 'device' } | Select-Object -First 1
    }
    if (-not $chosen) { $chosen = $parsedDevices[0] }
    $report.connection.status = $chosen.state
    $targetSerial = $chosen.serial

    if ($chosen.state -eq 'device') {
      # Collect serial props first so sanitizer knows them
      Add-KnownSerial (Invoke-AdbShell -Exe $adb -Command 'getprop ro.serialno' -TargetSerial $targetSerial)
      Add-KnownSerial (Invoke-AdbShell -Exe $adb -Command 'getprop ro.boot.serialno' -TargetSerial $targetSerial)

      # JSL-001: Device, SoC, OS, SELinux, RAM, CPU
      $props = @(
        'ro.product.manufacturer', 'ro.product.brand', 'ro.product.model',
        'ro.product.device', 'ro.hardware', 'ro.board.platform',
        'ro.soc.manufacturer', 'ro.soc.model', 'ro.product.cpu.abi',
        'ro.build.version.release', 'ro.build.version.sdk', 'ro.build.version.security_patch',
        'ro.build.display.id'
      )
      foreach ($p in $props) {
        $val = Invoke-AdbShell -Exe $adb -Command "getprop $p" -TargetSerial $targetSerial
        if ($val) { $report.device[$p] = Protect-SensitiveText $val }
      }
      $report.device['selinux'] = Invoke-AdbShell -Exe $adb -Command 'getenforce' -TargetSerial $targetSerial
      $memRaw = Invoke-AdbShell -Exe $adb -Command 'cat /proc/meminfo' -TargetSerial $targetSerial
      $memLines = ($memRaw -split "`r?`n") | Where-Object { $_ -match '^(MemTotal|MemAvailable):' }
      $report.device['memory'] = ($memLines -join ' | ')
      $cpuRaw = Invoke-AdbShell -Exe $adb -Command 'cat /proc/cpuinfo' -TargetSerial $targetSerial
      $cpuCount = (@($cpuRaw -split "`r?`n" | Where-Object { $_ -match '^processor\s*:' })).Count
      $report.device['cpuCores'] = [string]$cpuCount

      # JSL-001: Sensors (passive list from dumpsys sensorservice)
      $sensorRaw = Invoke-AdbShell -Exe $adb -Command 'dumpsys sensorservice' -TargetSerial $targetSerial
      $inList = $false
      $sensorLines = New-Object System.Collections.Generic.List[string]
      foreach ($l in ($sensorRaw -split "`r?`n")) {
        if ($l -match '^\s*Sensor List:') { $inList = $true; continue }
        if ($inList) {
          if ($l -match '^\s*Fusion States:|^\s*Active sensors:|^\s*Recent Sensor events:|^\s*Socket Buffer|^\s*===') { break }
          if ($l.Trim() -ne '') { $sensorLines.Add((Protect-SensitiveText $l.Trim())) | Out-Null }
        }
      }
      $report.sensors.list = @($sensorLines)
      $report.sensors.count = $sensorLines.Count
      $joinedSensors = $sensorLines -join "`n"
      $report.sensors.checklist = [ordered]@{
        accelerometer = ($joinedSensors -match '(?i)accel')
        gyroscope = ($joinedSensors -match '(?i)gyro')
        magnetometer = ($joinedSensors -match '(?i)magnet|compass')
        ambientLight = ($joinedSensors -match '(?i)light')
        proximity = ($joinedSensors -match '(?i)prox')
        barometer = ($joinedSensors -match '(?i)pressure|baro')
        stepCounter = ($joinedSensors -match '(?i)step')
        rotationVector = ($joinedSensors -match '(?i)rotation')
      }

      # JSL-001: Battery
      $batRaw = Invoke-AdbShell -Exe $adb -Command 'dumpsys battery' -TargetSerial $targetSerial
      foreach ($bl in ($batRaw -split "`r?`n")) {
        if ($bl -match '^\s*(AC powered|USB powered|level|scale|voltage|temperature|status|health|technology)\s*:\s*(.+)$') {
          $k = $Matches[1].Trim()
          $v = $Matches[2].Trim()
          if ($k -eq 'temperature' -and $v -match '^\d+$') {
            $report.battery['temperatureC'] = [math]::Round(([double]$v / 10.0), 1)
          } else {
            $report.battery[$k] = $v
          }
        }
      }

      # JSL-002: Storage & MicroSD
      $volumes = Invoke-AdbShell -Exe $adb -Command 'sm list-volumes all' -TargetSerial $targetSerial
      $dfRaw = Invoke-AdbShell -Exe $adb -Command 'df -h' -TargetSerial $targetSerial
      $dfLines = ($dfRaw -split "`r?`n") | Where-Object { $_ -match '^Filesystem|/data$|/storage' } | Select-Object -First 20
      $report.storage.volumes = Protect-SensitiveText $volumes
      $report.storage.df = Protect-SensitiveText ($dfLines -join "`n")
      $report.storage.microSdDetected = ($volumes -match '(?i)public:.*mounted|private:.*mounted')

      # Hardware Features (USB OTG, sensors, Vulkan, BLE, GNSS)
      $featRaw = Invoke-AdbShell -Exe $adb -Command 'pm list features' -TargetSerial $targetSerial
      $featCheck = @(
        'android.hardware.usb.host',
        'android.hardware.usb.accessory',
        'android.hardware.sensor.accelerometer',
        'android.hardware.sensor.gyroscope',
        'android.hardware.sensor.compass',
        'android.hardware.sensor.barometer',
        'android.hardware.location.gps',
        'android.hardware.wifi',
        'android.hardware.wifi.rtt',
        'android.hardware.bluetooth_le',
        'android.hardware.vulkan.level'
      )
      foreach ($f in $featCheck) {
        $matchLine = ($featRaw -split "`r?`n") | Where-Object { $_ -match ("^feature:" + [regex]::Escape($f) + "(=|$)") } | Select-Object -First 1
        $report.features[$f] = if ($matchLine) { $matchLine -replace '^feature:', '' } else { $false }
      }

      $allProps = (Invoke-AdbShell -Exe $adb -Command 'getprop' -TargetSerial $targetSerial) -split "`r?`n"
      $allPkgs = (Invoke-AdbShell -Exe $adb -Command 'pm list packages' -TargetSerial $targetSerial) -split "`r?`n"

      # JSL-014: MediaTek Modem (passive props + SELinux /dev boundary check)
      $report.radio.modem['baseband'] = Protect-SensitiveText (Invoke-AdbShell -Exe $adb -Command 'getprop gsm.version.baseband' -TargetSerial $targetSerial)
      $report.radio.modem['rilImpl'] = Protect-SensitiveText (Invoke-AdbShell -Exe $adb -Command 'getprop gsm.version.ril-impl' -TargetSerial $targetSerial)
      $mtkRadio = $allProps | Where-Object { $_ -match '(?i)ro\.vendor\.mtk_.*(md|radio|ril|ims|lte)|ro\.telephony\.default_network' } | Select-Object -First 15
      $report.radio.modem['mtkRadioProps'] = Protect-SensitiveText ($mtkRadio -join "`n")

      # JSL-015: Wi-Fi chipset/interface (strictly passive, NO scan, NO SSID/MAC)
      $report.radio.wifi['interface'] = Protect-SensitiveText (Invoke-AdbShell -Exe $adb -Command 'getprop wifi.interface' -TargetSerial $targetSerial)
      $wlanProps = $allProps | Where-Object { $_ -match '(?i)ro\.hardware\.wlan|ro\.vendor\.wlan|mtk_wcn|connsys|wifi\.direct|wlan\.driver' } | Select-Object -First 15
      $report.radio.wifi['wlanProps'] = Protect-SensitiveText ($wlanProps -join "`n")
      $report.radio.wifi['driverInfo'] = Protect-SensitiveText (Invoke-AdbShell -Exe $adb -Command 'cat /sys/class/net/wlan0/device/uevent' -TargetSerial $targetSerial)

      # JSL-016: FM Radio hardware/packages/dev
      $fmPkgs = $allPkgs | Where-Object { $_ -match '(?i)fmradio|radio\.fm|mediatek\.fm|motorola\.fm|\.fm$' }
      $report.radio.fm['packages'] = if ($fmPkgs) { Protect-SensitiveText ($fmPkgs -join ', ') } else { 'none' }
      $report.radio.fm['devNodes'] = Protect-SensitiveText (Invoke-AdbShell -Exe $adb -Command 'ls -l /dev/fm* /dev/radio*' -TargetSerial $targetSerial)
      $fmProps = $allProps | Where-Object { $_ -match '(?i)fmradio|mtk_fm|\.fm\.' } | Select-Object -First 10
      $report.radio.fm['props'] = Protect-SensitiveText ($fmProps -join "`n")

      # JSL-017: GNSS capabilities ONLY (strictly exclude coordinates/locations)
      $locRaw = (Invoke-AdbShell -Exe $adb -Command 'dumpsys location' -TargetSerial $targetSerial) -split "`r?`n"
      $gnssLines = $locRaw | Where-Object {
        $_ -match '(?i)Gnss|HardwareModel|YearOfHardware|MEASUREMENTS|NAVIGATION_MESSAGES|ANTENNA|Capabilities|mGnss|TOP_HAL|SUB_HAL' -and
        $_ -notmatch '(?i)lat|lon|location\[|last location|passive\[|fused\['
      } | Select-Object -First 30
      $report.radio.gnss['capabilities'] = Protect-SensitiveText ($gnssLines -join "`n")

      # JSL-018: Low-level diag / IQ / ttyC device visibility from unprivileged shell
      $diagRaw = (Invoke-AdbShell -Exe $adb -Command 'ls -l /dev/ttyC* /dev/ccci* /dev/emd* /dev/md* /dev/diag*' -TargetSerial $targetSerial) -split "`r?`n" | Select-Object -First 25
      $report.radio.iqAndDiagDevices = Protect-SensitiveText ($diagRaw -join "`n")
    }
  }
}

# Build clean Markdown summary
$md = New-Object System.Collections.Generic.List[string]
$md.Add('# JSL Hardware Probe — Informe pasivo y sanitizado')
$md.Add('')
$md.Add("- **Fecha UTC:** $($report.timestampUtc)")
$md.Add("- **Modo:** solo lectura pasivo (sin root, sin admin, sin activar cámara/micrófono/GPS ni escaneo Wi-Fi)")
$md.Add("- **Estado ADB:** ``$($report.connection.status)``")
if ($report.host.adbPath) { $md.Add("- **ADB:** $($report.host.adbVersion)") }
$md.Add('')

$md.Add('## 1. Detección USB en Windows')
if ($report.host.usbDevices.Count -eq 0) {
  $md.Add('- No se detectaron dispositivos USB Motorola/Android/MediaTek presentes en PnP.')
} else {
  foreach ($u in $report.host.usbDevices) {
    $md.Add("- [$($u.status)] **$($u.friendlyName)** ($($u.class)) · ``$($u.instanceId)``")
  }
}
$md.Add('')

if ($report.connection.status -eq 'device') {
  $md.Add('## 2. Dispositivo y sistema (JSL-001)')
  foreach ($k in $report.device.Keys) {
    $md.Add("- **${k}:** ``$($report.device[$k])``")
  }
  $md.Add('')

  $md.Add("## 3. Sensores físicos reportados ($($report.sensors.count) entradas)")
  $md.Add('')
  $md.Add('| Sensor | Detectado |')
  $md.Add('|---|---|')
  foreach ($k in $report.sensors.checklist.Keys) {
    $mark = if ($report.sensors.checklist[$k]) { 'Sí' } else { 'No' }
    $md.Add("| $k | $mark |")
  }
  $md.Add('')
  $md.Add('```text')
  foreach ($sl in $report.sensors.list) { $md.Add($sl) }
  $md.Add('```')
  $md.Add('')

  $md.Add('## 4. Batería')
  foreach ($k in $report.battery.Keys) {
    $md.Add("- **${k}:** ``$($report.battery[$k])``")
  }
  $md.Add('')

  $md.Add('## 5. Almacenamiento y MicroSD (JSL-002)')
  $md.Add("- **MicroSD montada detectada:** $($report.storage.microSdDetected)")
  $md.Add('```text')
  $md.Add($report.storage.volumes)
  $md.Add('---')
  $md.Add($report.storage.df)
  $md.Add('```')
  $md.Add('')

  $md.Add('## 6. Capacidades de hardware y USB OTG (JSL-013 / JSL-019)')
  foreach ($k in $report.features.Keys) {
    $md.Add("- **${k}:** ``$($report.features[$k])``")
  }
  $md.Add('')

  $md.Add('## 7. Radio, Módem, Wi-Fi, FM, GNSS y límites SELinux (JSL-014..018)')
  $md.Add('### Módem (JSL-014)')
  $md.Add("- **Baseband:** ``$($report.radio.modem['baseband'])``")
  $md.Add("- **RIL:** ``$($report.radio.modem['rilImpl'])``")
  if ($report.radio.modem['mtkRadioProps']) {
    $md.Add('```text')
    $md.Add($report.radio.modem['mtkRadioProps'])
    $md.Add('```')
  }
  $md.Add('### Wi-Fi pasivo (JSL-015)')
  $md.Add("- **Interfaz:** ``$($report.radio.wifi['interface'])``")
  $md.Add('```text')
  $md.Add($report.radio.wifi['wlanProps'])
  $md.Add('---')
  $md.Add($report.radio.wifi['driverInfo'])
  $md.Add('```')
  $md.Add('### Radio FM (JSL-016)')
  $md.Add("- **Paquetes FM:** ``$($report.radio.fm['packages'])``")
  $md.Add('```text')
  $md.Add($report.radio.fm['devNodes'])
  if ($report.radio.fm['props']) { $md.Add('---'); $md.Add($report.radio.fm['props']) }
  $md.Add('```')
  $md.Add('### GNSS capacidades (JSL-017)')
  $md.Add('```text')
  $md.Add($report.radio.gnss['capabilities'])
  $md.Add('```')
  $md.Add('### Nodos de diagnóstico / I-Q desde shell sin root (JSL-018)')
  $md.Add('```text')
  $md.Add($report.radio.iqAndDiagDevices)
  $md.Add('```')
} else {
  $md.Add('## Diagnóstico de conexión')
  switch ($report.connection.status) {
    'adb-missing' { $md.Add('- `adb.exe` no encontrado. Ejecutar con `-DownloadPortableAdb` o indicar `-AdbPath`.') }
    'no-device' { $md.Add('- ADB está disponible pero no ve ningún dispositivo. Verificar cable USB de datos, *Depuración USB* activada en el Moto G22 y controlador USB ADB en Windows.') }
    'unauthorized' { $md.Add('- Dispositivo detectado pero **no autorizado**: aceptar el diálogo «¿Permitir depuración por USB?» en la pantalla del Moto G22 y volver a ejecutar.') }
    default { $md.Add("- Estado reportado por ADB: ``$($report.connection.status)``.") }
  }
}

$mdText = Protect-SensitiveText ($md -join "`n")
$jsonText = Protect-SensitiveText ($report | ConvertTo-Json -Depth 6)

if ($OutputDir) {
  New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
  $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
  $mdFile = Join-Path $OutputDir "jsl-probe-$stamp.md"
  $jsonFile = Join-Path $OutputDir "jsl-probe-$stamp.json"
  Set-Content -LiteralPath $mdFile -Value $mdText -Encoding UTF8
  Set-Content -LiteralPath $jsonFile -Value $jsonText -Encoding UTF8
  Write-Host "Informes sanitizados guardados en:"
  Write-Host "  $mdFile"
  Write-Host "  $jsonFile"
}

Write-Output $mdText
