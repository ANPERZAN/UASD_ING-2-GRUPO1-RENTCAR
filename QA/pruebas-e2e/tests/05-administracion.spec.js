const { test, expect } = require('@playwright/test');
const { CLIENTE_CEDULA, PLACA_EXISTENTE, FOTO, unico, aviso, errorDeCampo, iniciarSesion, ir } = require('./helpers');

async function abrirNuevoVehiculo(page) {
  await ir(page, 'flota');
  // Las categorías llegan desde la API después de pintar la pantalla. Si se abre el formulario antes,
  // queda sin categorías (ver hallazgo en el informe), así que se espera a que el filtro las tenga.
  await expect.poll(() => page.locator('#catVeh option').count(), { timeout: 20_000 }).toBeGreaterThan(1);
  await page.getByRole('button', { name: 'Nuevo vehículo' }).click();
  const dlg = page.getByRole('dialog');
  await expect(dlg).toContainText('Agregar nuevo vehículo');
  return dlg;
}

async function llenarVehiculo(dlg, placa) {
  if (placa) await dlg.locator('input[name=placa]').fill(placa);
  await dlg.locator('select[name=categoriaId]').selectOption({ index: 1 });
  await dlg.locator('input[name=marca]').fill('Chevrolet');
  await dlg.locator('input[name=modelo]').fill('Cruze QA');
  await dlg.locator('input[name=anio]').fill('2023');
  await dlg.locator('select[name=color]').selectOption({ index: 1 });
  await dlg.locator('select[name=transmision]').selectOption({ index: 1 });
  await dlg.locator('input[name=capacidad]').fill('5');
  await dlg.locator('input[name=precioDia]').fill('3200');
  await dlg.locator('input[type=file]#vhFoto').setInputFiles(FOTO); // la foto es obligatoria
}

test.describe('Panel del administrador', () => {
  test.beforeEach(async ({ page }) => { await iniciarSesion(page, 'superadmin'); });

  test('CP-12 Registrar vehículo con datos válidos', async ({ page }) => {
    const placa = `QAT${unico().slice(-5)}`;
    const dlg = await abrirNuevoVehiculo(page);
    await llenarVehiculo(dlg, placa);
    await dlg.getByRole('button', { name: 'Guardar vehículo' }).click();
    await expect(aviso(page)).toContainText('Vehículo creado.');
    await page.locator('input[aria-label="Buscar vehículo"]').fill(placa);
    await expect(page.locator('tbody tr', { hasText: placa })).toHaveCount(1);
  });

  test('CP-13 Registrar vehículo sin placa', async ({ page }) => {
    const dlg = await abrirNuevoVehiculo(page);
    await llenarVehiculo(dlg, null);
    await dlg.getByRole('button', { name: 'Guardar vehículo' }).click();
    await expect(errorDeCampo(page, 'placa')).toHaveText('La placa es obligatoria.');
    await expect(dlg).toBeVisible();
  });

  test('CP-14 Registrar vehículo con placa duplicada', async ({ page }) => {
    const dlg = await abrirNuevoVehiculo(page);
    await llenarVehiculo(dlg, PLACA_EXISTENTE);
    await dlg.getByRole('button', { name: 'Guardar vehículo' }).click();
    await expect(errorDeCampo(page, 'placa')).toHaveText(/ya existe un vehículo con la placa/i);
    await expect(dlg).toBeVisible();
  });

  test('CP-33 Registrar cliente', async ({ page }) => {
    await ir(page, 'clientes');
    await page.getByRole('button', { name: 'Nuevo cliente' }).click();
    const dlg = page.getByRole('dialog');
    await dlg.locator('input[name=nombre]').fill('Cliente Playwright');
    await dlg.locator('input[name=cedula]').fill(`402${unico()}`);
    await dlg.locator('input[name=telefono]').fill('8095550199');
    await dlg.getByRole('button', { name: 'Registrar cliente' }).click();
    await expect(aviso(page)).toContainText('Cliente registrado.');
  });

  test('CP-49 Registrar cliente con cédula duplicada', async ({ page }) => {
    await ir(page, 'clientes');
    await page.getByRole('button', { name: 'Nuevo cliente' }).click();
    const dlg = page.getByRole('dialog');
    await dlg.locator('input[name=nombre]').fill('Cédula Repetida');
    await dlg.locator('input[name=cedula]').fill(CLIENTE_CEDULA());
    await dlg.getByRole('button', { name: 'Registrar cliente' }).click();
    await expect(errorDeCampo(page, 'cedula')).toHaveText(/ya existe un cliente con esa cédula/i);
  });

  test('CP-35 Panel de control con indicadores', async ({ page }) => {
    await ir(page, 'dashboard');
    for (const kpi of ['Ingresos del mes', 'Alquileres activos', 'Vencidos', 'Vehículos disponibles', 'Clientes']) {
      await expect(page.locator('.kpi', { hasText: kpi }).first()).toBeVisible();
    }
  });
});
