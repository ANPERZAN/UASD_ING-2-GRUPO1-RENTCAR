/* =========================================================
   CLIENTE GRAPHQL
   Un solo endpoint: POST {API_URL}/graphql
   Token en Authorization: Bearer <token>
========================================================= */

const Api = (() => {
  const cfg = window.AUTOGO_CONFIG || {};
  const BASE = (cfg.API_URL || '').replace(/\/+$/, '');
  const CLAVE = 'autogo.sesion';


  class ApiError extends Error {
    constructor(code, message) {
      super(message);
      this.code = code;
    }
  }


  /* Sesión */

  const utc = v => Date.parse(/Z$|[+-]\d\d:?\d\d$/.test(v) ? v : v + 'Z');

  function leer(st) {
    try { return JSON.parse(st.getItem(CLAVE)); } catch (e) { return null; }
  }

  let actual = leer(localStorage) || leer(sessionStorage);

  function sesion() {
    if (actual && actual.expiraEnUtc && utc(actual.expiraEnUtc) <= Date.now()) {
      cerrarSesion();
    }
    return actual;
  }

  function guardarSesion(auth, recordar) {
    if (recordar === undefined) recordar = actual ? actual.recordar : true;

    actual = {
      token: auth.token,
      expiraEnUtc: auth.expiraEnUtc,
      usuario: auth.usuario,
      recordar
    };

    try {
      localStorage.removeItem(CLAVE);
      sessionStorage.removeItem(CLAVE);
      (recordar ? localStorage : sessionStorage).setItem(CLAVE, JSON.stringify(actual));
    } catch (e) { /* sin almacenamiento: la sesión vive en memoria */ }

    return actual;
  }

  function actualizarUsuario(usuario) {
    if (actual) guardarSesion({ ...actual, usuario });
  }

  function cerrarSesion() {
    actual = null;
    try {
      localStorage.removeItem(CLAVE);
      sessionStorage.removeItem(CLAVE);
    } catch (e) { /* nada que limpiar */ }
  }

  const media = url => {
    if (!url) return null;
    if (/^(data:|blob:|https?:|img\/)/.test(url)) return url;
    return BASE + url;
  };


  /* Petición */

  async function pedir(op, query, variables = {}, archivo) {

    const headers = {};
    let body;

    if (actual && actual.token) headers.Authorization = 'Bearer ' + actual.token;

    if (archivo) {
      const fd = new FormData();

      fd.append('operations', JSON.stringify({
        query,
        variables: { ...variables, [archivo.campo]: null }
      }));
      fd.append('map', JSON.stringify({ 0: ['variables.' + archivo.campo] }));
      fd.append('0', archivo.file);

      headers['GraphQL-Preflight'] = '1';
      body = fd;
    } else {
      headers['Content-Type'] = 'application/json';
      body = JSON.stringify({ query, variables });
    }

    let res;

    try {
      res = await fetch(BASE + '/graphql', { method: 'POST', headers, body });
    } catch (e) {
      throw new ApiError(
        'SIN_CONEXION',
        'No se pudo conectar con el servidor. Revisa tu conexión e inténtalo de nuevo.'
      );
    }

    let json;

    try {
      json = await res.json();
    } catch (e) {
      if (res.status === 401) throw new ApiError('AUTH_NOT_AUTHENTICATED', 'Tu sesión expiró.');
      throw new ApiError('ERROR_INTERNO', 'El servidor respondió de forma inesperada.');
    }

    if (json.errors && json.errors.length) {
      const e = json.errors[0];
      throw new ApiError(
        (e.extensions && e.extensions.code) || 'ERROR_INTERNO',
        e.message || 'Ocurrió un error inesperado.'
      );
    }

    if (!json.data) throw new ApiError('ERROR_INTERNO', 'El servidor no devolvió datos.');

    return json.data[op];
  }


  /* Campos */

  const USUARIO = 'id nombre correo rol perfil debeCambiarPassword clienteId';
  const AUTH = `token expiraEnUtc usuario { ${USUARIO} }`;
  const CATEGORIA = 'id nombre';
  // Campos ampliados de vehículos requeridos por la interfaz final.
  const VEHICULO_EXTRA = cfg.VEHICULO_EXTRA === true;

  // Gestión completa de administradores y roles requerida por la interfaz final.
  const ADMIN_EXTRA = cfg.ADMIN_EXTRA === true;
  const ADMIN = 'id nombre correo rol perfil activo debeCambiarPassword ultimoAcceso: ultimoAccesoUtc fechaCreacion';
  const VEHICULO = 'id placa categoriaId categoria marca modelo anio precioDia estadoOperativo estadoActual mantenimientoHasta fotoUrl activo' +
    (VEHICULO_EXTRA ? ' color transmision capacidad observaciones' : '');
  const FINANCIERA = 'impuestoPct retencionPct recargoMoraPct retiroWalletClientePct';
  const COTIZACION = 'vehiculoId fechaInicio fechaFin dias precioDia subtotal impuesto retencion total';
  const CLIENTE = 'id nombre cedula correo telefono licenciaConducir activo tieneCuenta fechaCreacion';
  const ALQUILER = `id clienteId clienteNombre clienteCedula vehiculoId placa vehiculo canal fechaInicio fechaFinPactada fechaDevolucion precioDia dias montoBase impuestoAlquiler retencionAlquiler totalAlquiler diasMora subtotalMora recargoMora impuestoMora retencionMora montoMora diasNoUsados subtotalReembolso impuestoReembolso retencionReembolso creditoWallet montoTotal totalFacturado estado vencido diasRetraso observaciones fechaCreacion configFinanciera { ${FINANCIERA} }`;
  const OPERACION = `facturaId creditoWallet diasNoUsados alquiler { ${ALQUILER} }`;
  const DEVOLUCION = 'alquilerId fechaDevolucion diasMora montoMora montoBase subtotalAlquiler montoTotal recargoMora diasNoUsados subtotalReembolso impuestoReembolso retencionReembolso creditoWallet';
  const FACTURA = `id alquilerId tipo concepto monto subtotal impuesto retencion total desgloseModo metodoPago fechaEmision clienteId clienteNombre clienteCedula clienteTelefono clienteCorreo vehiculoId placa vehiculo categoria fechaInicio fechaFinPactada dias precioDia configFinanciera { ${FINANCIERA} }`;
  const DASHBOARD = 'totalClientes totalVehiculos vehiculosDisponibles vehiculosAlquilados vehiculosEnMantenimiento vehiculosFueraDeServicio alquileresActivos alquileresVencidos pendientesDevolucion ingresosTotales ingresosMes ingresosWalletMes';
  const WALLET = `saldo porcentajeRetiro movimientos { id tipo monto concepto fecha alquilerId configFinanciera { ${FINANCIERA} } }`;
  const CONFIGURACION = `nombreComercial rnc telefono correo direccion diasMantenimientoPostDevolucion permitirRetirosWallet diasAvisoVencimiento impuestoPct retencionPct recargoMoraPct retiroWalletClientePct`;

  const conexion = campos =>
    `totalCount pageInfo { hasNextPage hasPreviousPage startCursor endCursor } nodes { ${campos} }`;

  const PAG = '$first: Int, $after: String, $last: Int, $before: String';
  const PAG_ARGS = 'first: $first, after: $after, last: $last, before: $before';

  const pagina = (p = {}) => ({
    first: p.first ?? null,
    after: p.after ?? null,
    last: p.last ?? null,
    before: p.before ?? null
  });

  const ORDEN_ALQUILER = {
    reciente: '{ fechaCreacion: DESC }',
    vencimiento: '{ fechaFinPactada: ASC }'
  };


  return {
    VEHICULO_EXTRA,
    ADMIN_EXTRA,
    ApiError,
    sesion,
    guardarSesion,
    actualizarUsuario,
    cerrarSesion,
    media,


    /* Cuenta */

    login: (correo, password) => pedir('login',
      `mutation Login($correo: String!, $password: String!) {
        login(correo: $correo, password: $password) { ${AUTH} }
      }`, { correo, password }),

    registrarCliente: input => pedir('registrarCliente',
      `mutation Registro($input: RegistroClienteInput!) {
        registrarCliente(input: $input) { ${AUTH} }
      }`, { input }),

    me: () => pedir('me', `query Me { me { ${USUARIO} } }`),

    cambiarPassword: (passwordActual, passwordNueva) => pedir('cambiarPassword',
      `mutation CambiarPassword($passwordActual: String!, $passwordNueva: String!) {
        cambiarPassword(passwordActual: $passwordActual, passwordNueva: $passwordNueva) { ${AUTH} }
      }`, { passwordActual, passwordNueva }),

    solicitarRecuperacionPassword: correo => pedir('solicitarRecuperacionPassword',
      `mutation Recuperar($correo: String!) {
        solicitarRecuperacionPassword(correo: $correo)
      }`, { correo }),

    restablecerPassword: (token, passwordNueva) => pedir('restablecerPassword',
      `mutation Restablecer($token: String!, $passwordNueva: String!) {
        restablecerPassword(token: $token, passwordNueva: $passwordNueva)
      }`, { token, passwordNueva }),

    // El backend hoy sólo acepta { nombre, correo, passwordTemporal, rol }. El formulario
    // nuevo manda "perfil" (texto) y además "activo"/"forzarCambio", que el backend
    // todavía no admite (siempre crea activo y con cambio de contraseña obligatorio).
    crearAdministrador: input => pedir('crearAdministrador',
      `mutation CrearAdministrador($input: CrearAdministradorInput!) {
        crearAdministrador(input: $input) { ${ADMIN_EXTRA ? ADMIN : USUARIO} }
      }`, {
        input: {
          nombre: input.nombre,
          correo: input.correo,
          passwordTemporal: input.passwordTemporal,
          rol: (input.rol || input.perfil || 'Operador').toUpperCase() === 'SUPERADMINISTRADOR'
            ? 'ADMINISTRADOR' : 'OPERADOR'
        }
      }),

    administradores: ({ texto = null, perfil = null } = {}) => pedir('administradores',
      `query Administradores($texto: String, $perfil: String) {
        administradores(texto: $texto, perfil: $perfil) { ${ADMIN} }
      }`, { texto, perfil }),

    actualizarAdministrador: (id, input) => pedir('actualizarAdministrador',
      `mutation ActualizarAdministrador($id: Int!, $input: ActualizarAdministradorInput!) {
        actualizarAdministrador(id: $id, input: $input) { ${ADMIN} }
      }`, { id, input }),

    restablecerClaveAdministrador: (id, passwordTemporal) => pedir('restablecerClaveAdministrador',
      `mutation RestablecerClaveAdmin($id: Int!, $passwordTemporal: String!) {
        restablecerClaveAdministrador(id: $id, passwordTemporal: $passwordTemporal)
      }`, { id, passwordTemporal }),

    eliminarAdministrador: id => pedir('eliminarAdministrador',
      `mutation EliminarAdministrador($id: Int!) { eliminarAdministrador(id: $id) }`, { id }),


    /* Catálogo y vehículos */

    categorias: () => pedir('categorias', `query Categorias { categorias { ${CATEGORIA} } }`),

    vehiculosDisponibles: (fechaInicio, fechaFin, categoriaId = null) => pedir('vehiculosDisponibles',
      `query Disponibles($fechaInicio: LocalDate!, $fechaFin: LocalDate!, $categoriaId: Int) {
        vehiculosDisponibles(fechaInicio: $fechaInicio, fechaFin: $fechaFin, categoriaId: $categoriaId) { ${VEHICULO} }
      }`, { fechaInicio, fechaFin, categoriaId }),

    cotizarAlquiler: (vehiculoId, fechaInicio, fechaFin, yaComenzo = false) => pedir('cotizarAlquiler',
      `query Cotizar($vehiculoId: Int!, $fechaInicio: LocalDate!, $fechaFin: LocalDate!, $yaComenzo: Boolean!) {
        cotizarAlquiler(vehiculoId: $vehiculoId, fechaInicio: $fechaInicio, fechaFin: $fechaFin, yaComenzo: $yaComenzo) { ${COTIZACION} }
      }`, { vehiculoId, fechaInicio, fechaFin, yaComenzo }),

    vehiculo: id => pedir('vehiculo',
      `query Vehiculo($id: Int!) { vehiculo(id: $id) { ${VEHICULO} } }`, { id }),

    vehiculos: ({ texto = null, categoriaId = null, incluirInactivos = false, ...p } = {}) => pedir('vehiculos',
      `query Flota($texto: String, $categoriaId: Int, $incluirInactivos: Boolean! = false, ${PAG}) {
        vehiculos(texto: $texto, categoriaId: $categoriaId, incluirInactivos: $incluirInactivos, ${PAG_ARGS}, order: { placa: ASC }) {
          ${conexion(VEHICULO)}
        }
      }`, { texto, categoriaId, incluirInactivos, ...pagina(p) }),

    crearCategoria: nombre => pedir('crearCategoria',
      `mutation CrearCategoria($nombre: String!) { crearCategoria(nombre: $nombre) { ${CATEGORIA} } }`, { nombre }),

    actualizarCategoria: (id, nombre) => pedir('actualizarCategoria',
      `mutation ActualizarCategoria($id: Int!, $nombre: String!) { actualizarCategoria(id: $id, nombre: $nombre) { ${CATEGORIA} } }`, { id, nombre }),

    desactivarCategoria: id => pedir('desactivarCategoria',
      `mutation DesactivarCategoria($id: Int!) { desactivarCategoria(id: $id) }`, { id }),

    crearVehiculo: input => pedir('crearVehiculo',
      `mutation CrearVehiculo($input: VehiculoInput!) { crearVehiculo(input: $input) { ${VEHICULO} } }`, { input }),

    actualizarVehiculo: (id, input) => pedir('actualizarVehiculo',
      `mutation ActualizarVehiculo($id: Int!, $input: VehiculoInput!) {
        actualizarVehiculo(id: $id, input: $input) { ${VEHICULO} }
      }`, { id, input }),

    cambiarEstadoVehiculo: input => pedir('cambiarEstadoVehiculo',
      `mutation CambiarEstado($input: CambiarEstadoVehiculoInput!) {
        cambiarEstadoVehiculo(input: $input) { ${VEHICULO} }
      }`, { input }),

    subirFotoVehiculo: (id, file) => pedir('subirFotoVehiculo',
      `mutation SubirFoto($id: Int!, $foto: Upload!) {
        subirFotoVehiculo(id: $id, foto: $foto) { ${VEHICULO} }
      }`, { id }, { campo: 'foto', file }),

    desactivarVehiculo: id => pedir('desactivarVehiculo',
      `mutation DesactivarVehiculo($id: Int!) { desactivarVehiculo(id: $id) }`, { id }),

    reactivarVehiculo: id => pedir('reactivarVehiculo',
      `mutation ReactivarVehiculo($id: Int!) { reactivarVehiculo(id: $id) { ${VEHICULO} } }`, { id }),


    /* Clientes */

    clientes: ({ texto = null, incluirInactivos = false, ...p } = {}) => pedir('clientes',
      `query Clientes($texto: String, $incluirInactivos: Boolean! = false, ${PAG}) {
        clientes(texto: $texto, incluirInactivos: $incluirInactivos, ${PAG_ARGS}, order: { nombre: ASC }) {
          ${conexion(CLIENTE)}
        }
      }`, { texto, incluirInactivos, ...pagina(p) }),

    cliente: id => pedir('cliente',
      `query Cliente($id: Int!) { cliente(id: $id) { ${CLIENTE} } }`, { id }),

    miPerfil: () => pedir('miPerfil', `query MiPerfil { miPerfil { ${CLIENTE} } }`),

    crearCliente: input => pedir('crearCliente',
      `mutation CrearCliente($input: ClienteInput!) { crearCliente(input: $input) { ${CLIENTE} } }`, { input }),

    actualizarCliente: (id, input) => pedir('actualizarCliente',
      `mutation ActualizarCliente($id: Int!, $input: ClienteInput!) {
        actualizarCliente(id: $id, input: $input) { ${CLIENTE} }
      }`, { id, input }),

    desactivarCliente: id => pedir('desactivarCliente',
      `mutation DesactivarCliente($id: Int!) { desactivarCliente(id: $id) }`, { id }),


    /* Alquileres */

    crearAlquiler: input => pedir('crearAlquiler',
      `mutation CrearAlquiler($input: CrearAlquilerInput!) { crearAlquiler(input: $input) { ${OPERACION} } }`, { input }),

    misAlquileres: () => pedir('misAlquileres', `query MisAlquileres { misAlquileres { ${ALQUILER} } }`),

    alquileres: ({ clienteId = null, vehiculoId = null, estado = null, soloVencidos = false, orden = 'reciente', ...p } = {}) =>
      pedir('alquileres',
        `query Alquileres($clienteId: Int, $vehiculoId: Int, $estado: EstadoAlquiler, $soloVencidos: Boolean! = false, ${PAG}) {
          alquileres(clienteId: $clienteId, vehiculoId: $vehiculoId, estado: $estado, soloVencidos: $soloVencidos, ${PAG_ARGS}, order: ${ORDEN_ALQUILER[orden] || ORDEN_ALQUILER.reciente}) {
            ${conexion(ALQUILER)}
          }
        }`, { clienteId, vehiculoId, estado, soloVencidos, ...pagina(p) }),

    alquiler: id => pedir('alquiler',
      `query Alquiler($id: Int!) { alquiler(id: $id) { ${ALQUILER} } }`, { id }),

    modificarAlquiler: input => pedir('modificarAlquiler',
      `mutation ModificarAlquiler($input: ModificarAlquilerInput!) { modificarAlquiler(input: $input) { ${OPERACION} } }`, { input }),

    cancelarAlquiler: (alquilerId, motivo = null) => pedir('cancelarAlquiler',
      `mutation CancelarAlquiler($alquilerId: Int!, $motivo: String) {
        cancelarAlquiler(alquilerId: $alquilerId, motivo: $motivo) { ${OPERACION} }
      }`, { alquilerId, motivo }),

    cotizarDevolucion: (alquilerId, fechaDevolucion = null) => pedir('cotizarDevolucion',
      `query CotizarDevolucion($alquilerId: Int!, $fechaDevolucion: LocalDate) {
        cotizarDevolucion(alquilerId: $alquilerId, fechaDevolucion: $fechaDevolucion) { ${DEVOLUCION} }
      }`, { alquilerId, fechaDevolucion }),

    registrarDevolucion: input => pedir('registrarDevolucion',
      `mutation RegistrarDevolucion($input: DevolucionInput!) { registrarDevolucion(input: $input) { ${OPERACION} } }`, { input }),

    subirFotoDevolucion: (alquilerId, file) => pedir('subirFotoDevolucion',
      `mutation SubirFotoDevolucion($alquilerId: Int!, $foto: Upload!) { subirFotoDevolucion(alquilerId: $alquilerId, foto: $foto) }`,
      { alquilerId }, { campo: 'foto', file }),


    /* Facturas y dashboard */

    facturas: ({ clienteId = null, alquilerId = null, desde = null, hasta = null, ...p } = {}) => pedir('facturas',
      `query Facturas($clienteId: Int, $alquilerId: Int, $desde: LocalDate, $hasta: LocalDate, ${PAG}) {
        facturas(clienteId: $clienteId, alquilerId: $alquilerId, desde: $desde, hasta: $hasta, ${PAG_ARGS}, order: { fechaEmision: DESC }) {
          ${conexion(FACTURA)}
        }
      }`, { clienteId, alquilerId, desde, hasta, ...pagina(p) }),

    misFacturas: () => pedir('misFacturas', `query MisFacturas { misFacturas { ${FACTURA} } }`),

    factura: id => pedir('factura',
      `query Factura($id: Int!) { factura(id: $id) { ${FACTURA} } }`, { id }),

    /* Wallet GO */

    miWallet: () => pedir('miWallet', `query MiWallet { miWallet { ${WALLET} } }`),

    retirarWallet: () => pedir('retirarWallet',
      `mutation RetirarWallet { retirarWallet { montoRetirado montoCliente montoEmpresa saldo porcentajeCliente configFinanciera { ${FINANCIERA} } } }`),

    ingresosWallet: ({ desde = null, hasta = null } = {}) => pedir('ingresosWallet',
      `query IngresosWallet($desde: LocalDate, $hasta: LocalDate) {
        ingresosWallet(desde: $desde, hasta: $hasta) { id clienteNombre montoRetirado monto fecha }
      }`, { desde, hasta }),

    /* Configuración institucional: persistencia en backend */
    configuracion: () => pedir('configuracion',
      `query Configuracion { configuracion { ${CONFIGURACION} } }`),

    actualizarConfiguracion: input => pedir('actualizarConfiguracion',
      `mutation ActualizarConfiguracion($input: ConfiguracionInput!) { actualizarConfiguracion(input: $input) { ${CONFIGURACION} } }`, { input }),

    historialConfiguracion: () => pedir('historialConfiguracion',
      `query HistorialConfiguracion { historialConfiguracion { id fecha usuario cambios anteriorJson nuevoJson } }`),

    dashboard: () => pedir('dashboard', `query Dashboard { dashboard { ${DASHBOARD} } }`)
  };
})();