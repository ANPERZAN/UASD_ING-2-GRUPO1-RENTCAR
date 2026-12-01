const { test, expect } = require('@playwright/test');
const { ir, irCatalogo, base, fecha, fechaVista, interruptorRentar, vehiculoDisponible, dinero, dato, iniciarSesion } = require('./helpers');

const exito = page => page.getByRole('dialog').filter({ hasText: '¡Alquiler confirmado!' });
const irAMisAlquileres = page => exito(page).getByText('Mis alquileres', { exact: true }).click();

/** Abre el catálogo, toma un vehículo disponible y abre la confirmación. Devuelve { dlg, v }. */
async function abrirConfirmacion(page, desde, hasta, indice = 0) {
  await irCatalogo(page, desde, hasta);
  const v = await vehiculoDisponible(page, indice);
  await interruptorRentar(page, v.placa).click();
  const dlg = page.getByRole('dialog');
  await expect(dlg).toContainText('Confirmar alquiler');
  return { dlg, v };
}

/** Número del alquiler que muestra el aviso de éxito ("Tu alquiler #23 ..."). */
async function numeroAlquiler(page) {
  const texto = await exito(page).innerText();
  return texto.match(/#(\d+)/)[1];
}

test.describe('Alquileres y facturación', () => {
  test.beforeEach(async ({ page }) => { await iniciarSesion(page, 'cliente'); });

  test('CP-29 Cálculo de un alquiler de 3 días', async ({ page }) => {
    const { dlg, v } = await abrirConfirmacion(page, fecha(base()), fecha(base() + 3));
    await expect(dato(dlg, 'Días')).toHaveText('3');
    await expect(dato(dlg, 'Precio por día')).toHaveText(v.precioTexto);
    await expect(dato(dlg, 'Subtotal')).toHaveText(dinero(v.precio * 3));
  });

  test('CP-28 Cálculo del total de 7 días', async ({ page }) => {
    const { dlg, v } = await abrirConfirmacion(page, fecha(base() + 30), fecha(base() + 37));
    await expect(dato(dlg, 'Días')).toHaveText('7');
    await expect(dato(dlg, 'Subtotal')).toHaveText(dinero(v.precio * 7));
  });

  test('CP-22 / CP-30 Crear alquiler válido con método de pago', async ({ page }) => {
    const { dlg } = await abrirConfirmacion(page, fecha(base()), fecha(base() + 3));
    await dlg.locator('select[name=metodoPago]').selectOption({ label: 'Tarjeta' });
    // Si el cliente tiene saldo en Wallet GO, la app lo usa por defecto (casilla marcada).
    // Para probar el método elegido se desmarca.
    const wallet = dlg.locator('input[name=usarWallet]');
    if (await wallet.isVisible()) await wallet.uncheck();
    await dlg.getByRole('button', { name: 'Confirmar alquiler' }).click();
    await expect(exito(page)).toBeVisible();
    const n = await numeroAlquiler(page);

    await irAMisAlquileres(page);
    await expect(page).toHaveURL(/#\/mis-alquileres/);
    const fila = page.locator('tbody tr', { hasText: `#${n}` });
    await expect(fila).toHaveCount(1);
    await expect(fila).toContainText('Reserva');

    await ir(page, `factura/${n}`);
    await expect(page.getByText('Tarjeta').first()).toBeVisible();
  });

  test('CP-32 Doble clic en "Confirmar alquiler" registra un solo alquiler', async ({ page }) => {
    const d = base() + 5;
    const { dlg, v } = await abrirConfirmacion(page, fecha(d), fecha(d + 3), 1);
    await dlg.getByRole('button', { name: 'Confirmar alquiler' }).dblclick();
    await expect(exito(page)).toBeVisible();

    await irAMisAlquileres(page);
    const filas = page.locator('tbody tr', { hasText: v.placa }).filter({ hasText: fechaVista(d) });
    await expect(filas).toHaveCount(1);
  });

  test('CP-26 Cancelar un alquiler antes de la fecha de salida', async ({ page }) => {
    const d = base() + 20;
    const { dlg } = await abrirConfirmacion(page, fecha(d), fecha(d + 3));
    await dlg.getByRole('button', { name: 'Confirmar alquiler' }).click();
    await expect(exito(page)).toBeVisible();
    const n = await numeroAlquiler(page);
    await irAMisAlquileres(page);

    await page.locator('tbody tr', { hasText: `#${n}` }).getByRole('button', { name: 'Cancelar' }).click();
    const conf = page.getByRole('dialog');
    await expect(conf).toContainText('nota de crédito');
    await conf.locator('textarea[name=motivo]').fill('Prueba automatizada');
    await conf.getByRole('button', { name: 'Cancelar alquiler' }).click();

    await page.getByRole('button', { name: 'Todos' }).click();
    await expect(page.locator('tbody tr', { hasText: `#${n}` })).toContainText(/Cancelado/i);
  });

  test('CP-48 Consultar mis facturas', async ({ page }) => {
    await page.goto('/#/mis-facturas');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText(/mis facturas/i);
    await expect(page.locator('tbody tr').first()).toBeVisible();
  });
});
