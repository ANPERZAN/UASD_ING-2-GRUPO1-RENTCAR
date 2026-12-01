# AutoGo · Pruebas E2E con Playwright (frontend + backend en Azure)

Estas pruebas recorren la app publicada en Azure. Cubren los 29 casos del plan de pruebas y 3 verificaciones directas a la API GraphQL. Se ejecutan en escritorio (`chromium`) y en móvil (`movil`): 64 ejecuciones en total.

> Atención: escriben en la base de datos REAL. Cada corrida crea un cliente, varios alquileres (uno queda cancelado), un vehículo `QAT#####` y un cliente de mostrador.

## Requisitos
- Node.js 18 o superior
- Acceso a internet hacia Azure

## Instalación (una sola vez)
```bash
npm install
npx playwright install chromium
```

## Configuración
1. Copia `.env.ejemplo` como `.env`.
2. Completa los datos de un cliente que ya exista (correo, contraseña, nombre y cédula) y de un superadministrador sin cambio de contraseña pendiente.
3. `.env` está en `.gitignore`: no lo subas al repositorio.

## Ejecutar
```bash
npx playwright test                       # todo
npx playwright test --project=chromium    # solo escritorio
npx playwright test tests/05-administracion.spec.js   # un archivo
npx playwright show-report reporte        # abrir el reporte HTML
```

Cada caso guarda captura y video, y los que fallan guardan además el trace. Todo queda en la carpeta `reporte/`.

## Notas
- Las fechas de los alquileres se desplazan al azar entre 30 y 70 días por corrida (en móvil, 45 días más), para no chocar con reservas anteriores. `DESFASE_DIAS` en `.env` lo fija.
- Los casos de alquiler toman el primer vehículo disponible del catálogo, así que no dependen de un vehículo fijo. CP-14 usa la placa existente `QA112901`.
- En el catálogo, «Rentar» es un interruptor; la foto del vehículo es obligatoria.
