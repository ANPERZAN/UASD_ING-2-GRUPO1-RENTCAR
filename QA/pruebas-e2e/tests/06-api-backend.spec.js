// Verificaciones directas al backend GraphQL (sin pasar por la interfaz).
const { test, expect } = require('@playwright/test');
const { iniciarSesion } = require('./helpers');

const API = () => (process.env.API_URL || 'https://autogoapi-hebcevfdaeada5cf.canadacentral-01.azurewebsites.net') + '/graphql';
const CONSULTA_ADMIN = '{ clientes(incluirInactivos: false, first: 3) { nodes { id nombre } } }';

async function consultar(request, token) {
  const r = await request.post(API(), {
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    data: { query: CONSULTA_ADMIN },
  });
  return r.json();
}

test.describe('Backend (API GraphQL)', () => {
  test('API: consulta de administrador sin sesión es rechazada', async ({ request }) => {
    const j = await consultar(request, null);
    expect(j.data?.clientes ?? null).toBeNull();
    expect(j.errors?.[0]?.extensions?.code).toBe('AUTH_NOT_AUTHENTICATED');
  });

  test('API: consulta de administrador con rol cliente es rechazada', async ({ page, request }) => {
    await iniciarSesion(page, 'cliente');
    const token = await page.evaluate(() => JSON.parse(localStorage.getItem('autogo.sesion') || sessionStorage.getItem('autogo.sesion')).token);
    const j = await consultar(request, token);
    expect(j.data?.clientes ?? null).toBeNull();
    expect(j.errors?.[0]?.extensions?.code).toBe('AUTH_NOT_AUTHORIZED');
  });

  test('API: consulta de administrador con superadmin devuelve datos', async ({ page, request }) => {
    await iniciarSesion(page, 'superadmin');
    const token = await page.evaluate(() => JSON.parse(localStorage.getItem('autogo.sesion') || sessionStorage.getItem('autogo.sesion')).token);
    const j = await consultar(request, token);
    expect(j.errors).toBeUndefined();
    expect(Array.isArray(j.data.clientes.nodes)).toBe(true);
  });
});
