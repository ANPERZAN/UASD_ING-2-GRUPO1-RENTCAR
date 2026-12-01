const { test, expect } = require('@playwright/test');
const { CLIENTE_NOMBRE, iniciarSesion } = require('./helpers');

test.describe('Usuarios y roles', () => {
  test('CP-09 Consultar perfil', async ({ page }) => {
    await iniciarSesion(page, 'cliente');
    await page.goto('/#/perfil');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText(/mi perfil/i);
    await expect(page.locator('.perfil-cab h2')).toHaveText(CLIENTE_NOMBRE());
  });

  test('CP-10 Pantalla de administrador con rol cliente', async ({ page }) => {
    await iniciarSesion(page, 'cliente');
    for (const ruta of ['dashboard', 'flota', 'clientes', 'administradores']) {
      await page.goto(`/#/${ruta}`);
      await expect(page).toHaveURL(/#\/inicio/);
    }
  });

  test('CP-11 Acceso sin sesión a una pantalla protegida', async ({ page }) => {
    await page.goto('/#/mis-alquileres');
    await expect(page).toHaveURL(/#\/login\?next=mis-alquileres/);
  });
});
