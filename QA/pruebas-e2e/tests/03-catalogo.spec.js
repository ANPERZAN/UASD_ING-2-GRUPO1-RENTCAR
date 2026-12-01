const { test, expect } = require('@playwright/test');
const { PLACA_EXISTENTE, irCatalogo, base, fecha, errorDeCampo, tarjeta, interruptorRentar, vehiculoDisponible, iniciarSesion } = require('./helpers');

const exito = page => page.getByRole('dialog').filter({ hasText: '¡Alquiler confirmado!' });
const contador = page => page.getByText(/vehículo\(s\) disponible\(s\)/);

test.describe('Catálogo y disponibilidad', () => {
  test('CP-18 Buscar vehículos disponibles', async ({ page }) => {
    await irCatalogo(page, fecha(base()), fecha(base() + 3));
    await expect(contador(page)).toBeVisible();
    expect(await page.locator('article.veh-card').count()).toBeGreaterThan(0);
  });

  test('CP-20 Consultar información de un vehículo', async ({ page }) => {
    await irCatalogo(page, fecha(base()), fecha(base() + 3));
    const v = await vehiculoDisponible(page);
    const t = tarjeta(page, v.placa).first();
    await expect(t).toContainText(v.nombre);
    await expect(t).toContainText(`Placa ${v.placa}`);
    await expect(t).toContainText(/RD\$[\d,]+\.\d{2}/);
    expect(v.precio).toBeGreaterThan(0);
  });

  test('CP-21 Un vehículo alquilado no aparece en fechas ocupadas', async ({ page }) => {
    await iniciarSesion(page, 'cliente');
    const d = base() + 10;
    // Se alquila un vehículo disponible y luego se busca un rango que se cruza.
    await irCatalogo(page, fecha(d), fecha(d + 3));
    const v = await vehiculoDisponible(page);
    await interruptorRentar(page, v.placa).click();
    await page.getByRole('dialog').getByRole('button', { name: 'Confirmar alquiler' }).click();
    await expect(exito(page)).toBeVisible();

    await page.goto(`/#/catalogo?desde=${fecha(d + 1)}&hasta=${fecha(d + 4)}`);
    await page.reload();
    await expect(contador(page)).toBeVisible();
    await expect(tarjeta(page, `Placa ${v.placa}`)).toHaveCount(0);
  });

  test('CP-23 Fecha de entrega anterior a la de salida', async ({ page }) => {
    await page.goto('/#/catalogo');
    await page.locator('input[name=desde]').fill(fecha(15));
    await page.locator('input[name=hasta]').fill(fecha(12));
    await page.getByRole('button', { name: 'Buscar' }).click();
    await expect(errorDeCampo(page, 'hasta')).toHaveText('La entrega debe ser posterior a la salida.');
  });

  test('CP-25 Duración: 0 días se rechaza y 1 día se admite', async ({ page }) => {
    await page.goto('/#/catalogo');
    await page.locator('input[name=desde]').fill(fecha(15));
    await page.locator('input[name=hasta]').fill(fecha(15));
    await page.getByRole('button', { name: 'Buscar' }).click();
    await expect(errorDeCampo(page, 'hasta')).toHaveText('La entrega debe ser posterior a la salida.');

    await page.locator('input[name=hasta]').fill(fecha(16));
    await page.getByRole('button', { name: 'Buscar' }).click();
    await expect(page).toHaveURL(new RegExp(`hasta=${fecha(16)}`));
    await expect(contador(page)).toBeVisible();
  });

  test('CP-25 Duración: 90 días se admite y 91 se rechaza', async ({ page }) => {
    await page.goto('/#/catalogo');
    await page.locator('input[name=desde]').fill(fecha(15));
    await page.locator('input[name=hasta]').fill(fecha(106));
    await page.getByRole('button', { name: 'Buscar' }).click();
    await expect(errorDeCampo(page, 'hasta')).toHaveText('El alquiler no puede superar 90 días.');

    await page.locator('input[name=hasta]').fill(fecha(105));
    await page.getByRole('button', { name: 'Buscar' }).click();
    await expect(page).toHaveURL(new RegExp(`hasta=${fecha(105)}`));
  });
});
