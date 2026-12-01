---
name: web-moderno-seguro
description: Usa esta skill siempre que se vaya a crear o modificar un sitio web (HTML5, CSS3, JavaScript), para aplicar buenas prácticas de código moderno, evitar AI slop, evitar librerías y patrones de UI obsoletos, y seguir prácticas seguras en JS. Define además el estilo visual obligatorio: fondo oscuro, minimalista tipo Apple, bordes con radius y sin animaciones CSS ni JS.
---

# Skill: Sitios web modernos y seguros

## Aplicación

Aplicar obligatoriamente al crear o modificar cualquier sitio web o componente de UI.

## Stack y código moderno

- HTML5 semántico: `header`, `nav`, `main`, `section`, `article`, `footer`. Un solo `h1` por página. `lang`, `meta viewport` y `meta charset="utf-8"` siempre presentes.
- CSS3 moderno: variables CSS (`--token`), Grid y Flexbox, `clamp()` para tipografía fluida, `prefers-color-scheme`. Sin prefijos de vendor obsoletos ni hacks de navegadores antiguos.
- JavaScript moderno: ES modules, `const`/`let`, funciones flecha, `async/await`, `fetch`. Sin `var`, sin jQuery, sin callbacks anidados.
- Accesibilidad: contraste suficiente, `alt` en imágenes, `label` en formularios, foco visible, navegación por teclado.

## Evitar AI slop

- No usar texto de relleno genérico ni lorem ipsum en entregas finales.
- No duplicar bloques de código casi idénticos; extraer y reutilizar.
- No añadir secciones, badges, iconos ni comentarios decorativos que no se hayan pedido.
- No inventar dependencias, APIs ni datos. Escribir solo lo necesario.

## Evitar librerías y UI obsoletas

- Prohibido: Bootstrap, jQuery, Font Awesome, Moment.js, Animate.css, sliders/carruseles pesados, iconos por fuente.
- Preferir CSS nativo y JS nativo antes que cualquier dependencia. Si hace falta una librería, debe estar mantenida y ser imprescindible.
- Iconos como SVG inline, no fuentes de iconos.

## Prácticas seguras en JS

- Nunca insertar datos no confiables con `innerHTML`; usar `textContent` o `createElement`.
- Escapar y validar toda entrada del usuario (cliente y servidor).
- Usar `fetch` con HTTPS y manejar errores; no meter secretos ni claves en el frontend.
- Evitar `eval`, `new Function` y `document.write`.
- Cookies sensibles con `Secure`, `HttpOnly` y `SameSite`; nada crítico en `localStorage`.
- Añadir `rel="noopener noreferrer"` en enlaces `target="_blank"`.
- Aplicar CSP y no cargar scripts de orígenes no confiables.

## Estilo visual obligatorio

- Fondo oscuro.
- Diseño minimalista tipo Apple: mucho espacio en blanco (aire), jerarquía tipográfica clara, pocos elementos, sin adornos.
- Bordes con `border-radius`.
- **Nunca** aplicar animaciones: ni CSS (`transition`, `animation`, `@keyframes`) ni JS. Los cambios de estado son instantáneos.
