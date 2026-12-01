const { test, expect } = require('@playwright/test');
const { USUARIOS, CLIENTE_NOMBRE, unico, aviso, errorDeCampo, visible, iniciarSesion } = require('./helpers');

test.describe('Autenticación', () => {
  test('CP-01 Registro con datos válidos', async ({ page }) => {
    const id = unico();
    await page.goto('/#/registro');
    await page.locator('input[name=nombre]').fill('Prueba Playwright');
    await page.locator('input[name=correo]').fill(`pw${id}@prueba.com`);
    await page.locator('input[name=cedula]').fill(`402${id}`);
    await page.locator('input[name=password]').fill('Auto2026x');
    await page.locator('input[name=password2]').fill('Auto2026x');
    await page.locator('input[name=terminos]').check({ force: true });
    await page.getByRole('button', { name: 'Crear cuenta' }).click();

    await expect(aviso(page)).toContainText('¡Tu cuenta está lista!');
    await expect(page).toHaveURL(/#\/inicio/);
  });

  test('CP-02 Registro con correo ya existente', async ({ page }) => {
    await page.goto('/#/registro');
    await page.locator('input[name=nombre]').fill('Correo Repetido');
    await page.locator('input[name=correo]').fill(USUARIOS.cliente.correo);
    await page.locator('input[name=cedula]').fill(`402${unico()}`);
    await page.locator('input[name=password]').fill('Auto2026x');
    await page.locator('input[name=password2]').fill('Auto2026x');
    await page.locator('input[name=terminos]').check({ force: true });
    await page.getByRole('button', { name: 'Crear cuenta' }).click();

    await expect(errorDeCampo(page, 'correo')).toHaveText(/ya existe una cuenta con ese correo/i);
    await expect(page).toHaveURL(/#\/registro/);
  });

  test('CP-03 Registro con contraseña débil', async ({ page }) => {
    await page.goto('/#/registro');
    await page.locator('input[name=nombre]').fill('Clave Débil');
    await page.locator('input[name=correo]').fill(`debil${unico()}@prueba.com`);
    await page.locator('input[name=cedula]').fill(`402${unico()}`);
    await page.locator('input[name=password]').fill('1234');
    await page.locator('input[name=password2]').fill('1234');
    await page.getByRole('button', { name: 'Crear cuenta' }).click();

    await expect(errorDeCampo(page, 'password')).toHaveText(/al menos 8 caracteres/i);
    await expect(page).toHaveURL(/#\/registro/);
  });

  test('CP-04 Inicio de sesión correcto (cliente)', async ({ page }) => {
    await iniciarSesion(page, 'cliente');
    const primerNombre = CLIENTE_NOMBRE().split(' ')[0];
    await expect(page.getByRole('heading', { level: 1 })).toContainText(new RegExp(`hola, ${primerNombre}`, 'i'));
  });

  test('CP-04 Inicio de sesión correcto (administrador)', async ({ page }) => {
    await iniciarSesion(page, 'superadmin');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText(/panel de control/i);
  });

  test('CP-05 Inicio de sesión con contraseña incorrecta', async ({ page }) => {
    await page.goto('/#/login');
    await page.locator('input[name=correo]').fill(USUARIOS.cliente.correo);
    await page.locator('input[name=password]').fill('Incorrecta1');
    await page.getByRole('button', { name: 'Iniciar sesión' }).click();

    await expect(page.getByText(/correo o contraseña incorrectos/i)).toBeVisible();
    await expect(page).toHaveURL(/#\/login/);
    expect(await page.evaluate(() => localStorage.getItem('autogo.sesion') || sessionStorage.getItem('autogo.sesion'))).toBeNull();
  });

  test('CP-07 Sesión vencida', async ({ page }) => {
    await iniciarSesion(page, 'cliente');
    // Se fuerza el vencimiento del token guardado en el navegador.
    await page.evaluate(() => {
      for (const st of [localStorage, sessionStorage]) {
        const raw = st.getItem('autogo.sesion');
        if (!raw) continue;
        const s = JSON.parse(raw);
        s.expiraEnUtc = '2000-01-01T00:00:00Z';
        st.setItem('autogo.sesion', JSON.stringify(s));
      }
    });
    await page.goto('/#/mis-alquileres');
    await page.reload();
    await expect(page).toHaveURL(/#\/login/);
  });

  test('CP-08 Cierre de sesión', async ({ page }) => {
    await iniciarSesion(page, 'cliente');
    const botones = page.getByRole('button', { name: 'Cerrar sesión' });
    const menuMovil = page.locator('[data-menu-movil]');
    // Se espera a que la barra lateral (escritorio) o el botón de menú (teléfono) estén en pantalla.
    await expect(visible(botones.or(menuMovil))).toBeVisible();
    // En teléfono el botón está dentro del menú lateral: se abre solo si no hay uno visible.
    if ((await botones.filter({ visible: true }).count()) === 0) await visible(menuMovil).click();
    await visible(botones).click();
    await page.getByRole('dialog').getByRole('button', { name: 'Cerrar sesión' }).click();

    await expect(aviso(page)).toContainText('Sesión cerrada');
    await expect(page).toHaveURL(/#\/login/);

    await page.goto('/#/mis-alquileres');
    await expect(page).toHaveURL(/#\/login/);
  });
});
