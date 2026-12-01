[CmdletBinding()]
param(
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

$Lat = 37.9922
$Lon = -1.1307
$MurciaCodes = @('ES221', 'ES222', 'ES223', 'ES224', 'ES225')

function Get-MurciaNow {
    $tz = $null
    foreach ($id in @('Romance Standard Time', 'Europe/Madrid')) {
        try { $tz = [TimeZoneInfo]::FindSystemTimeZoneById($id); break } catch { }
    }
    if ($null -eq $tz) { return [DateTimeOffset]::Now }
    return [DateTimeOffset]([TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::UtcNow, $tz))
}

function Get-WeatherText([int]$Code) {
    switch ($Code) {
        0 { 'Despejado'; break }
        1 { 'Mayormente despejado'; break }
        2 { 'Parcialmente nublado'; break }
        3 { 'Nublado'; break }
        45 { 'Niebla'; break }
        48 { 'Niebla con escarcha'; break }
        51 { 'Llovizna ligera'; break }
        53 { 'Llovizna moderada'; break }
        55 { 'Llovizna densa'; break }
        56 { 'Llovizna helada ligera'; break }
        57 { 'Llovizna helada densa'; break }
        61 { 'Lluvia ligera'; break }
        63 { 'Lluvia moderada'; break }
        65 { 'Lluvia fuerte'; break }
        66 { 'Lluvia helada ligera'; break }
        67 { 'Lluvia helada fuerte'; break }
        71 { 'Nieve ligera'; break }
        73 { 'Nieve moderada'; break }
        75 { 'Nieve fuerte'; break }
        77 { 'Granos de nieve'; break }
        80 { 'Chubascos ligeros'; break }
        81 { 'Chubascos moderados'; break }
        82 { 'Chubascos violentos'; break }
        85 { 'Chubascos de nieve ligeros'; break }
        86 { 'Chubascos de nieve fuertes'; break }
        95 { 'Tormenta'; break }
        96 { 'Tormenta con granizo ligero'; break }
        99 { 'Tormenta con granizo fuerte'; break }
        default { "Código WMO $Code" }
    }
}

function Get-LevelText([int]$Level) {
    switch ($Level) {
        1 { 'verde'; break }
        2 { 'amarillo'; break }
        3 { 'naranja'; break }
        4 { 'rojo'; break }
        default { 'desconocido' }
    }
}

function Get-AwarenessLevel($Info) {
    foreach ($p in @($Info.parameter)) {
        if ("$($p.valueName)" -eq 'awareness_level') {
            $raw = "$($p.value)"
            $first = ($raw -split ';')[0].Trim()
            $n = 0
            if ([int]::TryParse($first, [ref]$n)) { return $n }
        }
    }
    switch ("$($Info.severity)") {
        'Minor' { return 2 }
        'Moderate' { return 3 }
        'Severe' { return 4 }
        'Extreme' { return 4 }
    }
    return 0
}

function Get-AwarenessType($Info) {
    foreach ($p in @($Info.parameter)) {
        if ("$($p.valueName)" -eq 'awareness_type') {
            $raw = "$($p.value)"
            return ($raw -split ';')[-1].Trim()
        }
    }
    return "$($Info.event)"
}

function Get-AlertType([string]$Event) {
    $e = $Event.ToLowerInvariant()
    if ($e -match 'viento|wind|racha') { return 'viento' }
    if ($e -match 'lluvia|precipit|rain') { return 'lluvia' }
    if ($e -match 'temperatur|calor|heat') { return 'temperatura' }
    if ($e -match 'tormenta|storm') { return 'tormenta' }
    if ($e -match 'nieve|snow') { return 'nieve' }
    if ($e -match 'niebla|fog') { return 'niebla' }
    if ($e -match 'costero|coastal|ola') { return 'costero' }
    return 'otro'
}

$now = Get-MurciaNow
$wx = $null
$wxError = $null
try {
    $wxUrl = "https://api.open-meteo.com/v1/forecast?latitude=$Lat&longitude=$Lon" +
        "&current=temperature_2m,apparent_temperature,relative_humidity_2m,precipitation,rain,wind_speed_10m,wind_gusts_10m,weather_code" +
        "&daily=temperature_2m_max,temperature_2m_min,precipitation_sum,wind_gusts_10m_max" +
        "&timezone=Europe%2FMadrid&forecast_days=1"
    $wx = Invoke-RestMethod -Uri $wxUrl -TimeoutSec 25
}
catch { $wxError = $_.Exception.Message }

$alerts = New-Object System.Collections.ArrayList
$alertError = $null
try {
    $feed = Invoke-RestMethod -Uri 'https://feeds.meteoalarm.org/api/v1/warnings/feeds-spain' -TimeoutSec 30
    $nowUtc = [DateTimeOffset]::UtcNow
    $candidates = New-Object System.Collections.ArrayList
    foreach ($warning in @($feed.warnings)) {
        $alert = $warning.alert
        if ($null -eq $alert) { continue }
        foreach ($info in @($alert.info)) {
            $expiresRaw = "$($info.expires)"
            $expires = $null
            if ($expiresRaw) { try { $expires = [DateTimeOffset]::Parse($expiresRaw) } catch { } }
            if ($expires -and $expires -lt $nowUtc) { continue }

            $level = Get-AwarenessLevel $info
            if ($level -lt 2) { continue }

            foreach ($area in @($info.area)) {
                $codes = @($area.geocode | ForEach-Object { "$($_.value)" })
                $isMurcia = $false
                foreach ($code in $codes) { if ($MurciaCodes -contains $code) { $isMurcia = $true } }
                if (-not $isMurcia) { continue }

                $event = "$($info.event)"
                $awarenessType = Get-AwarenessType $info
                $key = "$($alert.identifier)|$($area.areaDesc)|$($info.onset)|$awarenessType"
                [void]$candidates.Add([pscustomobject]@{
                    clave   = $key
                    idioma  = "$($info.language)"
                    tipo    = Get-AlertType "$awarenessType $event"
                    nivel   = Get-LevelText $level
                    evento  = $event
                    inicio  = "$($info.onset)"
                    fin     = $expiresRaw
                    area    = "$($area.areaDesc)"
                    fuente  = 'AEMET / MeteoAlarm'
                })
            }
        }
    }

    $ordered = $candidates |
        Sort-Object @{ Expression = { if ($_.idioma -like 'es*') { 0 } else { 1 } } } |
        Group-Object clave |
        ForEach-Object { $_.Group[0] }
    $alerts = @($ordered | Sort-Object @{ Expression = {
        switch ($_.nivel) { 'rojo' { 0 } 'naranja' { 1 } 'amarillo' { 2 } default { 3 } }
    } }, inicio)
}
catch { $alertError = $_.Exception.Message }

$local = New-Object System.Collections.ArrayList
$clima = $null
if ($null -ne $wx) {
    $cur = $wx.current
    $day = $wx.daily
    $temp = [double]$cur.temperature_2m
    $feels = [double]$cur.apparent_temperature
    $humidity = [double]$cur.relative_humidity_2m
    $wind = [double]$cur.wind_speed_10m
    $gust = [double]$cur.wind_gusts_10m
    $rainNow = [double]$cur.precipitation
    $wmo = [int]$cur.weather_code
    $tMax = [double](@($day.temperature_2m_max)[0])
    $tMin = [double](@($day.temperature_2m_min)[0])
    $rainDay = [double](@($day.precipitation_sum)[0])
    $gustMax = [double](@($day.wind_gusts_10m_max)[0])

    if ($gustMax -ge 80 -or $wind -ge 60) {
        $nivel = if ($gustMax -ge 80) { 'naranja' } else { 'amarillo' }
        [void]$local.Add([pscustomobject]@{ tipo = 'viento'; nivel = $nivel; motivo = "racha máx. hoy $gustMax km/h, viento actual $wind km/h" })
    }
    if ($rainDay -ge 20 -or $rainNow -ge 10) {
        $nivel = if ($rainDay -ge 40) { 'naranja' } else { 'amarillo' }
        [void]$local.Add([pscustomobject]@{ tipo = 'lluvia'; nivel = $nivel; motivo = "lluvia hoy $rainDay mm, actual $rainNow mm" })
    }
    if ($tMax -ge 35 -or $feels -ge 38) {
        $nivel = if ($tMax -ge 40) { 'naranja' } else { 'amarillo' }
        [void]$local.Add([pscustomobject]@{ tipo = 'temperatura'; nivel = $nivel; motivo = "máx. hoy $tMax °C, sensación $feels °C" })
    }

    $clima = [pscustomobject]@{
        temperatura_c        = $temp
        sensacion_termica_c  = $feels
        humedad_pct          = $humidity
        viento_kmh           = $wind
        rachas_kmh           = $gust
        lluvia_actual_mm     = $rainNow
        codigo_wmo           = $wmo
        descripcion          = Get-WeatherText $wmo
        max_hoy_c            = $tMax
        min_hoy_c            = $tMin
        lluvia_hoy_mm        = $rainDay
        racha_max_hoy_kmh    = $gustMax
    }
}

$resumen = 'No se pudo obtener el clima.'
if ($null -ne $clima) {
    $resumen = ("Murcia: {0} °C (sensación {1} °C), {2}, viento {3} km/h (rachas {4} km/h)." -f `
        $clima.temperatura_c, $clima.sensacion_termica_c, $clima.descripcion, $clima.viento_kmh, $clima.rachas_kmh)
    if ($alerts.Count -gt 0) {
        $resumen += " Alertas oficiales activas: " + (($alerts | ForEach-Object { "$($_.tipo) $($_.nivel)" }) -join ', ') + '.'
    }
    elseif ($null -eq $alertError) {
        $resumen += ' Sin alertas oficiales activas para la Región de Murcia.'
    }
}

$result = [pscustomobject]@{
    ubicacion       = 'Murcia, España'
    hora_local      = $now.ToString('yyyy-MM-dd HH:mm:ss zzz')
    zona_horaria    = 'Europe/Madrid'
    clima           = $clima
    alertas         = @($alerts)
    alertas_locales = @($local)
    errores         = [pscustomobject]@{ clima = $wxError; alertas = $alertError }
    resumen         = $resumen
    consultado_en   = $now.ToString('yyyy-MM-dd HH:mm:ss zzz')
}

if ($Json) {
    $result | ConvertTo-Json -Depth 8
    exit 0
}

Write-Output "Hora en Murcia: $($result.hora_local)"
if ($null -ne $clima) {
    Write-Output ("Clima: {0} °C | Sensación: {1} °C | Humedad: {2}% | {3}" -f `
        $clima.temperatura_c, $clima.sensacion_termica_c, $clima.humedad_pct, $clima.descripcion)
    Write-Output ("Viento: {0} km/h (rachas {1} km/h) | Lluvia actual: {2} mm" -f `
        $clima.viento_kmh, $clima.rachas_kmh, $clima.lluvia_actual_mm)
    Write-Output ("Hoy: máx {0} °C / mín {1} °C | lluvia {2} mm | racha máx {3} km/h" -f `
        $clima.max_hoy_c, $clima.min_hoy_c, $clima.lluvia_hoy_mm, $clima.racha_max_hoy_kmh)
}
else {
    Write-Output "Clima: no disponible ($wxError)"
}

if ($alerts.Count -gt 0) {
    Write-Output 'Alertas oficiales activas (AEMET / MeteoAlarm):'
    foreach ($a in $alerts) {
        Write-Output ("- [{0}] {1} ({2}) · {3} · hasta {4}" -f $a.nivel, $a.evento, $a.area, $a.inicio, $a.fin)
    }
}
elseif ($null -eq $alertError) {
    Write-Output 'Alertas oficiales: ninguna activa para la Región de Murcia.'
}
else {
    Write-Output "Alertas oficiales: no se pudo consultar ($alertError)"
}

if ($local.Count -gt 0) {
    Write-Output 'Avisos locales por umbral (informativos, no oficiales):'
    foreach ($l in $local) { Write-Output ("- {0} ({1}): {2}" -f $l.tipo, $l.nivel, $l.motivo) }
}
