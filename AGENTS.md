# AGENTS.md

## Regla principal: usar únicamente los lenguajes del repositorio

Todo el código nuevo, modificado, ejemplos, fragmentos y archivos generados deben escribirse **exclusivamente en los lenguajes que ya usa este repositorio**:

- **Frontend / UI:** Vala (GTK / Adwaita / Granite), con los archivos de build y recursos existentes (Meson, CSS, SVG, YAML/XML de escritorio).
- **Backend:** Go.
- **C / C++:** solo en los módulos existentes donde ya se use (por ejemplo, el código auxiliar de WebP), y sin introducir nuevas dependencias o lenguajes.
- **Build y configuración:** Meson, Makefile y los formatos ya presentes en el proyecto.

### Prohibiciones explícitas

- **No** introducir TypeScript ni JavaScript en el proyecto: no crear archivos `.ts`, `.tsx`, `.js`, `.jsx`, `.mjs`, `.cjs`, ni código incrustado en HTML/plantillas.
- **No** añadir Node.js, `package.json`, `npm`, `pnpm`, `yarn`, bundlers ni dependencias del ecosistema JS/TS.
- **No** reescribir lógica existente en TypeScript/JavaScript ni proponer soluciones basadas en esos lenguajes.
- Si una herramienta externa (por ejemplo, Google AI Studio) sugiere o genera código en TypeScript/JavaScript, **ignóralo y tradúcelo/impléntalo en el lenguaje correspondiente del repositorio**: Vala para el frontend y Go para el backend.
- No introducir otros lenguajes nuevos (Python, Rust, Java, etc.) salvo que el usuario lo pida explícitamente.

## Consistencia con el código existente

- Antes de crear o editar código, revisar los archivos cercanos y seguir sus convenciones de nombres, estructura, manejo de errores y estilo.
- Reutilizar las librerías, utilidades y patrones ya presentes en el proyecto antes de añadir dependencias nuevas.
- Mantener la separación actual: la UI y la lógica de presentación van en `frontend/` (Vala) y la lógica de negocio/WhatsApp va en `backend/` (Go).
- Si se modifica la API entre frontend y backend, actualizar ambos lados en sus lenguajes correspondientes y mantener los contratos existentes.

## Verificación

- Backend: `cd backend && go build ./... && go test ./...`
- Frontend: compilar con el flujo Meson/Makefile existente del proyecto.
- No dejar artefactos de build ni archivos temporales sin seguimiento en el repositorio.
