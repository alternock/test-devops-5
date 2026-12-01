---
name: murcia-tiempo
description: Consulta la hora, el clima, la sensación térmica y las alertas oficiales de viento, lluvia o alta temperatura en Murcia (España). Se usa cuando el usuario pregunta por la hora en Murcia, el tiempo o clima en Murcia, la temperatura, la sensación térmica, o avisos de viento, lluvia o calor en Murcia, Cartagena, Lorca, Mazarrón o la Región de Murcia.
license: BSD-3-Clause
compatibility: PowerShell 5.1+ con acceso a api.open-meteo.com y feeds.meteoalarm.org
metadata:
  version: "1.0.0"
  fuentes: "Open-Meteo (clima) + AEMET/MeteoAlarm (avisos oficiales)"
---

# Murcia: hora, clima y alertas

## Auto-aplicación

- Esta skill se activa cuando la petición menciona **Murcia** junto con **hora, tiempo, clima, temperatura, sensación térmica, viento, lluvia o alerta**.
- opencode no tiene campo `autoApply`: la skill se carga sola cuando el modelo la selecciona por coincidencia con la `description`. No se recarga en caliente; tras editarla hay que reiniciar opencode.
- Para forzarla siempre en un proyecto, añade a `AGENTS.md`: «Para cualquier pregunta sobre hora o clima de Murcia, usa la skill `murcia-tiempo`.»

## Datos fijos (esencial)

| Dato | Valor |
| --- | --- |
| Coordenadas | lat `37.9922`, lon `-1.1307` (Murcia capital) |
| Zona horaria | `Europe/Madrid` (Windows: `Romance Standard Time`) |
| Códigos EMMA de la Región de Murcia | `ES221` Altiplano, `ES222` Noroeste, `ES223` Vega del Segura, `ES224` Valle del Guadalentín/Lorca/Águilas, `ES225` Campo de Cartagena y Mazarrón |
| Clima | `https://api.open-meteo.com/v1/forecast` (sin clave) |
| Avisos oficiales | `https://feeds.meteoalarm.org/api/v1/warnings/feeds-spain` (AEMET) |

## Ejecución

Desde la raíz del proyecto:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .opencode/skills/murcia-tiempo/scripts/consulta.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .opencode/skills/murcia-tiempo/scripts/consulta.ps1 -Json
```

`-Json` devuelve el objeto completo (ideal para procesar). Sin `-Json` devuelve un resumen legible.

## Qué devuelve

```json
{
  "ubicacion": "Murcia, España",
  "hora_local": "2026-11-26 02:15:00 +01:00",
  "zona_horaria": "Europe/Madrid",
  "clima": {
    "temperatura_c": 8.4,
    "sensacion_termica_c": 6.4,
    "humedad_pct": 69,
    "viento_kmh": 3.2,
    "rachas_kmh": 6.5,
    "lluvia_actual_mm": 0.0,
    "codigo_wmo": 0,
    "descripcion": "Despejado",
    "max_hoy_c": 18.0,
    "min_hoy_c": 7.0,
    "lluvia_hoy_mm": 0.0,
    "racha_max_hoy_kmh": 20.0
  },
  "alertas": [{ "tipo": "viento", "nivel": "amarillo", "evento": "...", "inicio": "...", "fin": "...", "area": "...", "fuente": "AEMET / MeteoAlarm" }],
  "alertas_locales": [{ "tipo": "temperatura", "nivel": "amarillo", "motivo": "..." }],
  "errores": { "clima": null, "alertas": null },
  "resumen": "Murcia: 8.4 °C (sensación 6.4 °C), Despejado, viento 3.2 km/h (rachas 6.5 km/h). Sin alertas oficiales activas para la Región de Murcia."
}
```

## Reglas de interpretación

- **Hora**: siempre en `Europe/Madrid`, con fecha y zona horaria.
- **Sensación térmica**: usa `apparent_temperature` de Open-Meteo; no la calcules a mano.
- **Alertas oficiales**: solo cuentan los avisos de MeteoAlarm cuyo `EMMA_ID` esté en `ES221`–`ES225` y cuya hora `expires` no haya pasado. Son la fuente autoritativa.
- **Niveles**: `Minor` = amarillo, `Moderate` = naranja, `Severe`/`Extreme` = rojo.
- **Umbrales locales** (informativos, NO sustituyen a AEMET):
  - Viento: viento ≥ 60 km/h o racha máx. ≥ 80 km/h.
  - Lluvia: ≥ 20 mm en el día o ≥ 10 mm en la observación actual.
  - Temperatura: máx. ≥ 35 °C o sensación ≥ 38 °C.
- Si no hay avisos, responde «sin alertas oficiales activas»; **no inventes** alertas ni valores.
- Indica siempre la hora de la consulta y la fuente. Si una fuente falla, dilo y entrega lo que sí esté disponible.
- Ante aviso rojo o riesgo alto, remite a AEMET y al 112; no des consejos médicos.

## Licencia

BSD-3-Clause. Consulta `LICENSE`.
