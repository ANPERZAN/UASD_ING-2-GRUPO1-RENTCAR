// Utilidades compartidas por las pruebas E2E de AutoGo contra Azure (frontend + backend).
const path = require('path');
const { test, expect } = require('@playwright/test');

function requerida(nombre) {
  const v = process.env[nombre];
  if (!v) throw new Error(`Falta la variable ${nombre} en el archivo .env`);
  return v;
}

const USUARIOS = {
  get cliente() { return { correo: requerida('CLIENTE_CORREO'), password: requerida('CLIENTE_PASSWORD') }; },
  get superadmin() { return { correo: requerida('ADMIN_CORREO'), password: requerida('ADMIN_PASSWORD') }; },
};
const CLIENTE_NOMBRE = () => requerida('CLIENTE_NOMBRE');
const CLIENTE_CEDULA = () => requerida('CLIENTE_CEDULA').replace(/\D/g, '');

const FOTO = path.join(__dirname, 'foto.png');

// Placa que existe en la base de Azure (para el caso de placa duplicada).
const PLACA_EXISTENTE = 'QA112901';

/** Días de desfase de esta corrida; el proyecto móvil usa un tramo distinto para no chocar con escritorio. */
function base() {
  const d = Number(process.env.DESFASE_DIAS) || 30;
  return d + (test.info().project.name === 'movil' ? 45 : 0);
}

/** Fecha local (YYYY-MM-DD) a n días de hoy. */
function fecha(n) {
  const d = new Date();
  d.setDate(d.getDate() + n);
  const p = x => String(x).padStart(2, '0');
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`;
}
/** La misma fecha en formato dd/mm/aaaa, como la muestra la app. */
const fechaVista = n => fecha(n).split('-').reverse().join('/');

const unico = () => String(Date.now()).slice(-8);

const aviso = page => page.locator('#avisos');
const errorDeCampo = (page, campo) => page.locator(`[data-campo="${campo}"] .err`);
const tarjeta = (page, nombre) => page.locator('article.veh-card', { hasText: nombre });
/** En el catálogo, "Rentar" es un interruptor (checkbox oculto dentro de un label). */
const interruptorRentar = (page, texto) => tarjeta(page, texto).first().locator('label.veh-liq-toggle-wrap');

/** Toma un vehículo disponible del catálogo ya cargado (el índice permite elegir otro distinto). */
async function vehiculoDisponible(page, indice = 0) {
  const tarjetas = page.locator('article.veh-card');
  await expect(tarjetas.first()).toBeVisible();
  const t = tarjetas.nth(indice);
  const meta = await t.locator('.meta').innerText();          // "2022 · Placa QA112901"
  const precioTexto = (await t.locator('.precio b').innerText()).trim(); // "RD$2,500.00"
  return {
    placa: meta.match(/Placa\s+(\S+)/)[1],
    nombre: (await t.locator('h3, h2, .nombre').first().innerText()).trim(),
    precioTexto,
    precio: Number(precioTexto.replace(/[^0-9.]/g, '')),
  };
}
const dinero = n => 'RD$' + n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
/** Primer elemento visible (en móvil hay copias ocultas en el menú lateral). */
const visible = loc => loc.filter({ visible: true }).first();
const dato = (dlg, etiqueta) => dlg.locator('dt', { hasText: new RegExp(`^${etiqueta}$`) }).locator('xpath=following-sibling::dd[1]');

async function iniciarSesion(page, tipo) {
  const u = USUARIOS[tipo];
  await page.goto('/#/login');
  await page.locator('input[name=correo]').fill(u.correo);
  await page.locator('input[name=password]').fill(u.password);
  await page.getByRole('button', { name: 'Iniciar sesión' }).click();
  await expect(page).toHaveURL(tipo === 'cliente' ? /#\/inicio/ : /#\/dashboard/);
  // Se espera a que la pantalla inicial termine de cargar SUS DATOS antes de navegar a otra.
  // Motivo: defecto del router (hallazgo 12): si se navega mientras Inicio/Panel aún carga,
  // esa carga termina después y pinta su pantalla encima de la nueva.
  if (tipo === 'cliente') await expect(page.getByText('Accesos rápidos')).toBeVisible({ timeout: 30_000 });
  else await expect(page.locator('.kpi', { hasText: 'Ingresos del mes' }).first()).toBeVisible({ timeout: 30_000 });
}

/** Abre el catálogo con un rango de fechas y espera a que aparezcan vehículos (reintenta si la app redirige). */
async function irCatalogo(page, desde, hasta) {
  await expect(async () => {
    await page.goto(`/#/catalogo?desde=${desde}&hasta=${hasta}`);
    await expect(page.locator('article.veh-card').first()).toBeVisible({ timeout: 8000 });
  }).toPass({ timeout: 30_000 });
}

/** Navega a una ruta de la app y confirma que llegó (reintenta si la app redirige a mitad de carga). */
async function ir(page, ruta) {
  await expect(async () => {
    await page.goto(`/#/${ruta}`);
    await expect(page).toHaveURL(new RegExp(`#/${ruta}`), { timeout: 3000 });
  }).toPass({ timeout: 20_000 });
}

module.exports = {
  USUARIOS, CLIENTE_NOMBRE, CLIENTE_CEDULA, FOTO, PLACA_EXISTENTE, base,
  fecha, fechaVista, unico, aviso, errorDeCampo, tarjeta, interruptorRentar, vehiculoDisponible, dinero, visible, dato, iniciarSesion, ir, irCatalogo,
};
