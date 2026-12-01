---
name: deploy
description: Compila main.html en dist/index.html totalmente minificado ejecutando node minify.js. Úsalo cuando el usuario pida desplegar, publicar, compilar, minificar o regenerar dist/index.html a partir de main.html.
---

# Deploy: main.html → dist/index.html minificado

`main.html` es la fuente legible donde se trabaja. `dist/index.html` es el artefacto generado y minificado; `dist/` es lo único que se sirve. **Nunca edites `dist/index.html` a mano**: se sobrescribe en cada deploy.

## Flujo

1. Edita `main.html` con los cambios.
2. Si las dependencias aún no están instaladas, ejecuta `npm ci` en la raíz del proyecto.
3. Desde la raíz del proyecto ejecuta:

   ```
   node minify.js
   ```

4. El script crea `dist/` si no existe y escribe `dist/index.html`. Minifica el JavaScript con Terser y actualiza el hash CSP del script marcado con `data-deploy-csp`. Muestra los tamaños y el ahorro; aborta sin escribir ante un error.
5. Verifica que `dist/index.html` empieza por `<!DOCTYPE html>` y termina en `</html>`.

## Verificación opcional

```
node server.js
```

- `server.js` sirve únicamente `dist/` en http://127.0.0.1:8000 (`/` → `dist/index.html`).
- `main.html`, `minify.js` y `server.js` no se exponen.
- Auditoría: `npx -y lighthouse@latest http://127.0.0.1:8000`

## Reglas

- No editar `dist/index.html` directamente (es generado).
- No minificar `server.js`.
- Si cambia el diseño o el contenido, hazlo en `main.html` y vuelve a ejecutar `node minify.js`.
- El script requiere Node.js y las dependencias instaladas con `npm ci`.
