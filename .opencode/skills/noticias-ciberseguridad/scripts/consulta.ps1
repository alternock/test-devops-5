[CmdletBinding()]
param(
    [switch]$Json,
    [int]$Dias = 7,
    [int]$Max = 2
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

$now = [DateTimeOffset]::UtcNow
$dias = [Math]::Max(1, $Dias)
$maxNoticias = [Math]::Max(1, $Max)
$cutoff = $now.AddDays(-$dias)
$cutoffUnix = [long]$cutoff.ToUnixTimeSeconds()
$kevCutoff = $now.AddDays(-[Math]::Max($dias, 30))

$TechPatterns = [ordered]@{
    'nodejs'     = '\b(node\.?js|npm|express|nestjs|electron)\b'
    'golang'     = '\b(golang|go\s+(module|modules|stdlib|standard library|language|team|crypto|runtime|project))\b'
    'php'        = '\b(php|composer|laravel|symfony|wordpress|drupal|magento|joomla)\b'
    'aws'        = '\b(aws|amazon web services|s3|ec2|iam|lambda|cloudfront|cognito|route\s?53|eks|rds)\b'
    'opencode'   = '\bopencode\b'
    'openrouter' = '\bopen\s?router\b'
}

$SecurityPattern = '\b(security|secure|vulnerab\w*|vuln\b|cve-\d{4}|exploit\w*|hack\w*|breach\w*|leak\w*|malware|ransomware|attack\w*|threat\w*|flaw\w*|patch\w*|advisory|zero[- ]?day|0[- ]?day|backdoor|phishing|ddos|rce|injection|xss|ssrf|takeover|compromis\w*|stolen|credential\w*|bypass|denial of service)\b'

$HackPattern = '\b(breach\w*|hack\w*|exploit\w*|ransomware|zero[- ]?day|0[- ]?day|backdoor|malware|trojan|botnet|takeover|hijack\w*|deface\w*|ddos|phishing|leak\w*|compromis\w*|stolen|exfiltrat\w*|infostealer|supply[- ]chain)\b'

function ConvertTo-Plain([string]$Html) {
    if ([string]::IsNullOrWhiteSpace($Html)) { return '' }
    $t = $Html -replace '<[^>]+>', ' '
    try { $t = [System.Net.WebUtility]::HtmlDecode($t) } catch { }
    $t = $t -replace '\s+', ' '
    return $t.Trim()
}

function Get-SeveridadTexto([string]$S) {
    switch ($S) {
        'critical' { return 'critica' }
        'high'     { return 'alta' }
        'moderate' { return 'media' }
        'medium'   { return 'media' }
        'low'      { return 'baja' }
        default    { return '' }
    }
}

function Get-Tipo([string]$Lower) {
    if ($Lower -match '\b(breach\w*|leak\w*|compromis\w*|stolen|exfiltrat\w*)\b') { return 'violacion de datos' }
    if ($Lower -match '\b(hack\w*|exploit\w*|ransomware|zero[- ]?day|0[- ]?day|backdoor|malware|trojan|botnet|takeover|hijack\w*|deface\w*|ddos|phishing|infostealer)\b') { return 'hacking/exploit' }
    if ($Lower -match '\b(vulnerab\w*|vuln\b|cve-\d{4}|rce|injection|xss|ssrf|traversal|deserializ\w*|bypass)\b') { return 'vulnerabilidad' }
    return 'general'
}

function New-Candidate {
    param(
        [string]$Titulo,
        [string]$Resumen,
        [string]$Fuente,
        [string]$Url,
        [datetimeoffset]$Fecha,
        [string]$Severidad = '',
        [string]$Cve = '',
        [int]$Puntos = 0,
        [int]$Comentarios = 0,
        [bool]$Kev = $false,
        [string[]]$TechForzada = @()
    )

    $lower = ("$Titulo $Resumen").ToLowerInvariant()

    $techs = @()
    foreach ($k in $TechPatterns.Keys) {
        if ($lower -match $TechPatterns[$k]) { $techs += $k }
    }
    foreach ($t in $TechForzada) { if ($t) { $techs += $t } }
    $techs = @($techs | Select-Object -Unique)
    if ($techs.Count -eq 0) { return $null }
    if ($lower -notmatch $SecurityPattern) { return $null }

    $hackHits = ([regex]::Matches($lower, $HackPattern)).Count
    $tipo = Get-Tipo $lower

    $score = 50
    if ($hackHits -gt 0) { $score += 60 + [Math]::Min(30, ($hackHits - 1) * 10) }
    if ($tipo -eq 'violacion de datos' -or $tipo -eq 'hacking/exploit') { $score += 30 }
    switch ($Severidad) {
        'critical' { $score += 35 }
        'high'     { $score += 25 }
        'medium'   { $score += 10 }
    }
    if ($Kev) { $score += 70 }

    $ageHours = ($now - $Fecha).TotalHours
    if ($ageHours -le 24) { $score += 30 }
    elseif ($ageHours -le 72) { $score += 20 }
    elseif ($ageHours -le 168) { $score += 10 }

    if ($Puntos -gt 0) { $score += [Math]::Min(40, [int]($Puntos / 4)) }
    if ($Comentarios -gt 0) { $score += [Math]::Min(20, [int]($Comentarios / 2)) }

    switch ($Fuente) {
        'CISA KEV'        { $score += 25 }
        'GitHub Advisory' { $score += 20 }
        'Hacker News'     { $score += 10 }
        default           { $score += 5 }
    }

    $sevTexto = Get-SeveridadTexto $Severidad

    return [pscustomobject]@{
        titulo     = $Titulo.Trim()
        resumen    = $Resumen.Trim()
        tecnologia = ($techs -join ', ')
        tipo       = $tipo
        severidad  = $sevTexto
        puntuacion = $score
        fuente     = $Fuente
        url        = $Url
        fecha      = $Fecha.ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss') + ' UTC'
        cve        = $Cve
        metricas   = [pscustomobject]@{
            puntos_hn             = $Puntos
            comentarios_hn        = $Comentarios
            explotada_activamente = $Kev
        }
    }
}

function Get-DedupKey([string]$Texto) {
    $x = $Texto.ToLowerInvariant() -replace '[^a-z0-9]+', ''
    if ($x.Length -gt 70) { $x = $x.Substring(0, 70) }
    return $x
}

$candidates = New-Object System.Collections.ArrayList
$errores = @{}

# 1) Hacker News (Algolia): señal de viralidad por puntos y comentarios
foreach ($q in @('nodejs', 'node.js', 'golang', 'php', 'aws', 'opencode', 'openrouter')) {
    try {
        $u = "https://hn.algolia.com/api/v1/search?query=$([uri]::EscapeDataString($q))&tags=story&numericFilters=created_at_i%3E$cutoffUnix&hitsPerPage=50"
        $r = Invoke-RestMethod -Uri $u -TimeoutSec 25
        foreach ($h in @($r.hits)) {
            if (-not $h.title) { continue }
            $fecha = $now
            if ($h.created_at_i) { $fecha = [DateTimeOffset]::FromUnixTimeSeconds([long]$h.created_at_i) }
            $resumen = ConvertTo-Plain "$($h.story_text)"
            $url = if ($h.url) { "$($h.url)" } else { "https://news.ycombinator.com/item?id=$($h.objectID)" }
            $c = New-Candidate -Titulo "$($h.title)" -Resumen $resumen -Fuente 'Hacker News' -Url $url -Fecha $fecha -Puntos ([int]$h.points) -Comentarios ([int]$h.num_comments)
            if ($null -ne $c) { [void]$candidates.Add($c) }
        }
    }
    catch { $errores["hackernews:$q"] = $_.Exception.Message }
}

# 2) GitHub Security Advisories: ecosistemas npm, go y composer
$ecosistemas = [ordered]@{ 'npm' = 'nodejs'; 'go' = 'golang'; 'composer' = 'php' }
$ghHeaders = @{ 'User-Agent' = 'opencode-skill-noticias'; 'Accept' = 'application/vnd.github+json' }
foreach ($eco in $ecosistemas.Keys) {
    try {
        $u = "https://api.github.com/advisories?ecosystem=$eco&per_page=50&sort=published&direction=desc"
        $r = Invoke-RestMethod -Uri $u -Headers $ghHeaders -TimeoutSec 30
        foreach ($a in @($r)) {
            if ($a.withdrawn_at) { continue }
            $fecha = $now
            if ($a.published_at) { try { $fecha = [DateTimeOffset]::Parse($a.published_at) } catch { } }
            if ($fecha -lt $cutoff) { continue }
            $sev = "$($a.severity)".ToLowerInvariant()
            $resumen = ConvertTo-Plain "$($a.summary). $($a.description)"
            if ($resumen.Length -gt 400) { $resumen = $resumen.Substring(0, 400) + '...' }
            $c = New-Candidate -Titulo "$($a.summary)" -Resumen $resumen -Fuente 'GitHub Advisory' -Url "$($a.html_url)" -Fecha $fecha -Severidad $sev -Cve "$($a.cve_id)" -TechForzada @($ecosistemas[$eco])
            if ($null -ne $c) { [void]$candidates.Add($c) }
        }
    }
    catch { $errores["github:$eco"] = $_.Exception.Message }
}

# 3) CISA KEV: vulnerabilidades explotadas activamente (prioridad máxima)
try {
    $kev = Invoke-RestMethod -Uri 'https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json' -TimeoutSec 45
    foreach ($v in @($kev.vulnerabilities)) {
        $fecha = $now
        if ($v.dateAdded) { try { $fecha = [DateTimeOffset]::Parse($v.dateAdded) } catch { } }
        if ($fecha -lt $kevCutoff) { continue }
        $texto = "$($v.vendorProject) $($v.product) $($v.vulnerabilityName)"
        $resumen = ConvertTo-Plain "$($v.shortDescription)"
        $c = New-Candidate -Titulo $texto -Resumen $resumen -Fuente 'CISA KEV' -Url "https://nvd.nist.gov/vuln/detail/$($v.cveID)" -Fecha $fecha -Severidad 'critical' -Cve "$($v.cveID)" -Kev $true
        if ($null -ne $c) { [void]$candidates.Add($c) }
    }
}
catch { $errores['cisa_kev'] = $_.Exception.Message }

# 4) RSS de medios de seguridad
$feeds = @(
    @{ nombre = 'The Hacker News';   url = 'https://feeds.feedburner.com/TheHackersNews' },
    @{ nombre = 'BleepingComputer';  url = 'https://www.bleepingcomputer.com/feed/' },
    @{ nombre = 'SecurityWeek';      url = 'https://feeds.feedburner.com/securityweek' },
    @{ nombre = 'Help Net Security'; url = 'https://www.helpnetsecurity.com/feed/' }
)
foreach ($f in $feeds) {
    try {
        $resp = Invoke-WebRequest -Uri $f.url -TimeoutSec 30 -UseBasicParsing
        [xml]$doc = $resp.Content
        $items = $doc.SelectNodes("//*[local-name()='item' or local-name()='entry']")
        foreach ($item in $items) {
            $titulo = ''
            $tNode = $item.SelectSingleNode("*[local-name()='title']")
            if ($tNode) { $titulo = ConvertTo-Plain "$($tNode.InnerText)" }
            if (-not $titulo) { continue }

            $link = ''
            $lNode = $item.SelectSingleNode("*[local-name()='link']")
            if ($lNode) {
                if ($lNode.GetAttribute('href')) { $link = $lNode.GetAttribute('href') }
                elseif ("$($lNode.InnerText)".Trim()) { $link = "$($lNode.InnerText)".Trim() }
            }

            $desc = ''
            foreach ($n in @('description', 'summary', 'encoded', 'content')) {
                $d = $item.SelectSingleNode("*[local-name()='$n']")
                if ($d -and "$($d.InnerText)".Trim()) { $desc = ConvertTo-Plain "$($d.InnerText)"; break }
            }
            if ($desc.Length -gt 400) { $desc = $desc.Substring(0, 400) + '...' }

            $dateRaw = ''
            foreach ($n in @('pubDate', 'published', 'updated', 'date')) {
                $d = $item.SelectSingleNode("*[local-name()='$n']")
                if ($d -and "$($d.InnerText)".Trim()) { $dateRaw = "$($d.InnerText)".Trim(); break }
            }
            $fecha = $now
            if ($dateRaw) {
                $parsed = [DateTimeOffset]::MinValue
                if ([DateTimeOffset]::TryParse($dateRaw, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$parsed)) { $fecha = $parsed }
            }
            if ($fecha -lt $cutoff) { continue }

            $c = New-Candidate -Titulo $titulo -Resumen $desc -Fuente $f.nombre -Url $link -Fecha $fecha
            if ($null -ne $c) { [void]$candidates.Add($c) }
        }
    }
    catch { $errores["rss:$($f.nombre)"] = $_.Exception.Message }
}

# Bonus por CVE cubierta por varias fuentes (mayor repercusión)
$cveCounts = @{}
foreach ($c in $candidates) {
    if ($c.cve) { $cveCounts[$c.cve] = [int]$cveCounts[$c.cve] + 1 }
}
foreach ($c in $candidates) {
    if ($c.cve -and $cveCounts[$c.cve] -ge 2) { $c.puntuacion = [int]$c.puntuacion + 20 }
}

$ordenadas = @($candidates | Sort-Object -Property @{ Expression = { $_.puntuacion }; Descending = $true }, @{ Expression = { $_.fecha }; Descending = $true })

$seleccion = New-Object System.Collections.ArrayList
$vistosTitulo = @{}
$vistosUrl = @{}
$vistosCve = @{}
foreach ($c in $ordenadas) {
    if ($seleccion.Count -ge $maxNoticias) { break }
    $tk = Get-DedupKey $c.titulo
    $uk = ($c.url -replace '\?.*$', '').ToLowerInvariant()
    if ($tk -and $vistosTitulo.ContainsKey($tk)) { continue }
    if ($uk -and $vistosUrl.ContainsKey($uk)) { continue }
    if ($c.cve -and $vistosCve.ContainsKey($c.cve)) { continue }
    if ($tk) { $vistosTitulo[$tk] = $true }
    if ($uk) { $vistosUrl[$uk] = $true }
    if ($c.cve) { $vistosCve[$c.cve] = $true }
    [void]$seleccion.Add($c)
}

$noticias = @($seleccion)

$partes = New-Object System.Collections.ArrayList
$i = 0
foreach ($n in $noticias) {
    $i++
    [void]$partes.Add(("#{0} [{1}] {2} - {3} ({4})" -f $i, $n.tipo, $n.titulo, $n.fuente, $n.fecha))
}

if ($noticias.Count -gt 0) {
    $resumen = "Noticias de ciberseguridad (ultimos $dias dias, priorizando brechas y hackeos): " + ($partes -join ' | ')
}
else {
    $resumen = "No se encontraron noticias de ciberseguridad recientes sobre nodejs, golang, php, aws, opencode u openrouter (ultimos $dias dias)."
}
if ($errores.Count -gt 0) { $resumen += " Fuentes con error: " + (($errores.Keys) -join ', ') + '.' }

$result = [pscustomobject]@{
    consultado_en    = $now.ToString('yyyy-MM-dd HH:mm:ss') + ' UTC'
    ventana_dias     = $dias
    tecnologias      = @('nodejs', 'golang', 'php', 'aws', 'opencode', 'openrouter')
    total_candidatas = $candidates.Count
    noticias         = $noticias
    errores          = [pscustomobject]$errores
    resumen          = $resumen
}

if ($Json) {
    $result | ConvertTo-Json -Depth 8
    exit 0
}

Write-Output "Consulta: $($result.consultado_en) | ventana: $dias dias | candidatas: $($candidates.Count)"
if ($noticias.Count -eq 0) {
    Write-Output 'Sin noticias relevantes en la ventana consultada.'
}
else {
    $i = 0
    foreach ($n in $noticias) {
        $i++
        Write-Output ''
        Write-Output ("{0}. [{1}] {2}" -f $i, $n.tipo, $n.titulo)
        $sev = if ($n.severidad) { $n.severidad } else { 'n/d' }
        Write-Output ("   Tecnologia: {0} | Severidad: {1} | Puntuacion: {2}" -f $n.tecnologia, $sev, $n.puntuacion)
        if ($n.cve) { Write-Output ("   CVE: {0}" -f $n.cve) }
        if ($n.resumen) { Write-Output ("   {0}" -f $n.resumen) }
        Write-Output ("   Fuente: {0} | {1} | {2}" -f $n.fuente, $n.fecha, $n.url)
    }
}
if ($errores.Count -gt 0) {
    Write-Output ''
    Write-Output ('Fuentes con error: ' + (($errores.GetEnumerator() | ForEach-Object { "$($_.Key) ($($_.Value))" }) -join '; '))
}
