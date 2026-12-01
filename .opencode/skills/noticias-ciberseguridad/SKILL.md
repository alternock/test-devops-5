---
name: noticias-ciberseguridad
description: Devuelve las 2 noticias virales del momento sobre ciberseguridad de tecnologías (nodejs, golang, php, aws, opencode, openrouter), priorizando brechas de datos, hackeos y vulnerabilidades explotadas. Úsala cuando el usuario pida noticias, novedades, alertas, hackeos, filtraciones, violaciones de datos o CVEs de Node.js, Go, PHP, AWS, opencode u OpenRouter.
---

# Noticias virales de ciberseguridad

## Auto-aplicación

- Se activa cuando la petición menciona **noticias, novedades, alertas, hackeos, filtraciones, violaciones de datos, vulnerabilidades o CVEs** junto con alguna de estas tecnologías: **nodejs, golang, php, aws, opencode, openrouter**.
- opencode no tiene campo `autoApply`: la skill se carga sola cuando el modelo la selecciona por coincidencia con la `description`. Tras editarla hay que reiniciar opencode.
- Para forzarla en un proyecto, añade a `AGENTS.md`: «Para noticias de ciberseguridad de nodejs, golang, php, aws, opencode u openrouter, usa la skill `noticias-ciberseguridad`.»

## Objetivo

Devolver **2 noticias** (por defecto) del momento, ordenadas por relevancia y viralidad, **dando prioridad a brechas de datos, hackeos y explotación activa** sobre esas tecnologías. No es un listado exhaustivo de CVEs: es una selección curada de lo más comentado/grave.

## Datos fijos (fuentes, sin claves)

| Fuente | Endpoint | Aporta |
| --- | --- | --- |
| Hacker News (Algolia) | `https://hn.algolia.com/api/v1/search` | Viralidad real: puntos y comentarios |
| GitHub Security Advisories | `https://api.github.com/advisories` | Avisos oficiales npm (`nodejs`), go (`golang`), composer (`php`) |
| CISA KEV | `https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json` | Vulnerabilidades **explotadas activamente** |
| The Hacker News | `https://feeds.feedburner.com/TheHackersNews` | Prensa de seguridad |
| BleepingComputer | `https://www.bleepingcomputer.com/feed/` | Prensa de seguridad |
| SecurityWeek | `https://feeds.feedburner.com/securityweek` | Prensa de seguridad |
| Help Net Security | `https://www.helpnetsecurity.com/feed/` | Prensa de seguridad |

Tecnologías y patrones: `nodejs` (node.js, npm, express, nestjs, electron), `golang` (golang, go modules, go stdlib), `php` (php, composer, laravel, symfony, wordpress, drupal, magento, joomla), `aws` (aws, amazon web services, s3, ec2, iam, lambda, cloudfront, cognito, route53, eks, rds), `opencode`, `openrouter`.

## Ejecución

Desde la raíz del proyecto:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .opencode/skills/noticias-ciberseguridad/scripts/consulta.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .opencode/skills/noticias-ciberseguridad/scripts/consulta.ps1 -Json
powershell -NoProfile -ExecutionPolicy Bypass -File .opencode/skills/noticias-ciberseguridad/scripts/consulta.ps1 -Dias 3 -Max 2 -Json
```

Parámetros:

- `-Dias <n>`: ventana temporal en días (por defecto `7`).
- `-Max <n>`: número de noticias a devolver (por defecto `2`).
- `-Json`: devuelve el objeto completo (ideal para procesar).

## Qué devuelve

```json
{
  "consultado_en": "2026-11-26 01:38:28 UTC",
  "ventana_dias": 7,
  "tecnologias": ["nodejs", "golang", "php", "aws", "opencode", "openrouter"],
  "total_candidatas": 85,
  "noticias": [
    {
      "titulo": "Hackers now exploit critical Drupal RCE flaw to hijack sites",
      "resumen": "The Drupal security team has confirmed that a critical vulnerability...",
      "tecnologia": "php",
      "tipo": "hacking/exploit",
      "severidad": "",
      "puntuacion": 205,
      "fuente": "BleepingComputer",
      "url": "https://www.bleepingcomputer.com/news/security/...",
      "fecha": "2026-11-25 10:10:20 UTC",
      "cve": "",
      "metricas": { "puntos_hn": 0, "comentarios_hn": 0, "explotada_activamente": false }
    }
  ],
  "errores": {},
  "resumen": "Noticias de ciberseguridad (ultimos 7 dias, priorizando brechas y hackeos): ..."
}
```

Campos de cada noticia:

- `tipo`: `violacion de datos`, `hacking/exploit`, `vulnerabilidad` o `general`.
- `tecnologia`: tecnologías detectadas (puede haber varias).
- `severidad`: `critica`, `alta`, `media`, `baja` o vacío si la fuente no la aporta.
- `puntuacion`: ranking interno (ver abajo).
- `metricas.puntos_hn` / `comentarios_hn`: señal de viralidad en Hacker News.
- `metricas.explotada_activamente`: `true` si está en CISA KEV.

## Cómo puntúa (orientativo)

Base por coincidencia de tecnología, más bonus por:

- Términos de brecha/hackeo (`breach`, `hack`, `exploit`, `ransomware`, `zero-day`, `leak`, `backdoor`, `supply chain`…): +60 y más.
- Tipo `violacion de datos` o `hacking/exploit`: +30.
- Explotada activamente (CISA KEV): +70 y severidad crítica.
- Severidad `critical` +35 / `high` +25 / `medium` +10.
- Recencia: ≤24 h +30, ≤72 h +20, ≤7 días +10.
- Viralidad HN: hasta +40 por puntos y +20 por comentarios.
- Autoridad de fuente: CISA KEV +25, GitHub Advisory +20, Hacker News +10, prensa +5.
- Mismo CVE en varias fuentes: +20.

Se descartan noticias sin tecnología objetivo o sin términos de seguridad, y se deduplica por título, URL y CVE.

## Reglas de interpretación

- Entrega **exactamente `-Max` noticias** (2 por defecto). Si hay menos candidatas válidas, entrega las que haya y dilo; **no inventes** noticias ni valores.
- **Prioriza** las de tipo `violacion de datos` / `hacking/exploit` y las marcadas como explotadas activamente.
- Indica siempre: título, tecnología, tipo, fuente, fecha y **URL**. Añade el CVE si existe.
- La fuente autoritativa de explotación activa es **CISA KEV**; los avisos de **GitHub** son la referencia oficial de los ecosistemas npm/go/composer; los **puntos de Hacker News** son solo una señal de viralidad, no de gravedad.
- Si una fuente falla, el campo `errores` lo indica: menciona qué fuente falló y entrega lo disponible.
- GitHub limita a 60 peticiones/hora sin token; si aparece un error 403, espera o indica la limitación.
- No des consejos médicos ni legales; ante una brecha activa, remite a la fuente oficial y al equipo de seguridad correspondiente.
