import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'dart:convert';
import 'package:intl/intl.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('geoproy_otav1.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    return await openDatabase(join(dbPath, filePath), version: 1, onCreate: _createDB);
  }

  Future _createDB(Database db, int version) async {
    // 1. TABLA PROYECTOS (Nivel Estratégico e Institucional)
    await db.execute('''CREATE TABLE proyectos (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      nombre TEXT NOT NULL,
      contratista TEXT,
      administrador_contrato TEXT,
      contacto_comunidad TEXT,
      monto_total REAL,             
      presupuesto_devengado REAL DEFAULT 0.0,
      saldo REAL DEFAULT 0.0,
      porcentaje_avance REAL DEFAULT 0.0,
      
      -- Flujo de Estados Solicitado
      estado_proyecto TEXT DEFAULT 'Idea de Proyecto', 
      estado_sistema TEXT DEFAULT 'Inicio',  -- Semáforo técnico (A tiempo/Atrasado)
      
      alerta_atraso INTEGER DEFAULT 0, 
      prioridad TEXT DEFAULT 'MEDIA',
      observacion TEXT,
      canton TEXT DEFAULT 'OTAVALO',
      parroquia TEXT,
      barrio TEXT,
      plazo INTEGER, 
      fecha_inicio TEXT,
      fecha_final TEXT,
      categoria_obra TEXT, 
      foto_inicial TEXT,
      foto_final TEXT,
      coordenadas_maestras TEXT,
      
      -- Campos Adicionales Técnicos (No obligatorios)
      elaborado_por TEXT,
      revisado_por TEXT,
      aprobado_por TEXT,
      porcentaje_utilidades REAL DEFAULT 0.0,
      porcentaje_imprevistos REAL DEFAULT 0.0,
      porcentaje_gastos_generales REAL DEFAULT 0.0,
      porcentaje_fiscalizacion REAL DEFAULT 0.0,
      fecha_elaboracion TEXT,
      fecha_aprobacion TEXT,
      presupuesto_referencial REAL DEFAULT 0.0,
      antecedentes TEXT,
      justificacion TEXT,
      marco_legal TEXT,
      objetivos TEXT,
      descripcion_general TEXT,
      conclusiones TEXT,
      recomendaciones TEXT
    )''');

    // 2. TABLA HITOS_GRUPOS (Capítulos de Obra)
    await db.execute('''CREATE TABLE hitos_grupos (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      proyecto_id INTEGER,
      nombre TEXT,
      FOREIGN KEY (proyecto_id) REFERENCES proyectos (id) ON DELETE CASCADE
    )''');

    // 3. TABLA HITOS / RUBROS (Nivel Técnico - Actualizada con campos solicitados)
    await db.execute('''CREATE TABLE hitos (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      grupo_id INTEGER, 
      rubro TEXT, 
      descripcion TEXT,
      fecha_inicio TEXT, 
      plazo INTEGER, 
      fecha_fin TEXT, 
      unidad TEXT, 
      cantidad REAL, 
      precio_unitario REAL, 
      total REAL, 
      estado TEXT DEFAULT 'Inicio',
      fotografia TEXT,
      cumplido INTEGER DEFAULT 0,
      -- Nuevos campos técnicos no obligatorios
      especificaciones_tecnicas TEXT,
      observacion TEXT,
      elaborado_por TEXT,
      porcentaje_indirectos REAL DEFAULT 0.0,
      costo_indirectos REAL DEFAULT 0.0,
      vae REAL DEFAULT 0.0,
      cpc TEXT,
      FOREIGN KEY (grupo_id) REFERENCES hitos_grupos (id) ON DELETE CASCADE
    )''');

    // 4. TABLA GEOGRAFIAS (Evidencia GIS Multimedia)
    await db.execute('''CREATE TABLE geografias (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      hito_id INTEGER, 
      tipo_geo TEXT, 
      descripcion TEXT,
      coordenadas TEXT,
      fotografia TEXT, 
      audio TEXT,      
      FOREIGN KEY (hito_id) REFERENCES hitos (id) ON DELETE CASCADE
    )''');
  }

  // --- FUNCIONES DE CÁLCULO Y AUDITORÍA ---

  String _calcularFechaFinal(String fechaInicio, int dias) {
    try {
      DateTime inicio = DateFormat('yyyy-MM-dd').parse(fechaInicio);
      return DateFormat('yyyy-MM-dd').format(inicio.add(Duration(days: dias)));
    } catch (e) { return fechaInicio; }
  }

  Future<void> _auditarProyecto(int proyectoId) async {
    final db = await instance.database;
    var resProy = await db.query('proyectos', where: 'id = ?', whereArgs: [proyectoId]);
    if (resProy.isEmpty) return;
    var proy = resProy.first;

    var resSum = await db.rawQuery('''
      SELECT SUM(h.total) as devengado FROM hitos h 
      JOIN hitos_grupos hg ON h.grupo_id = hg.id 
      WHERE hg.proyecto_id = ? AND h.cumplido = 1''', [proyectoId]);

    double montoTotal = (proy['monto_total'] as num).toDouble();
    double devengado = (resSum.first['devengado'] as num?)?.toDouble() ?? 0.0;
    double porcentaje = (devengado / (montoTotal > 0 ? montoTotal : 1)) * 100;

    DateTime inicio = DateFormat('yyyy-MM-dd').parse(proy['fecha_inicio'] as String);
    int diasTrans = DateTime.now().difference(inicio).inDays;
    double avanceTiempoTeorico = (diasTrans / (proy['plazo'] as int)) * 100;

    int alerta = (porcentaje < avanceTiempoTeorico - 15) ? 1 : 0;

    await db.update('proyectos', {
      'presupuesto_devengado': devengado,
      'saldo': montoTotal - devengado,
      'porcentaje_avance': porcentaje.clamp(0, 100),
      'estado_sistema': (alerta == 1) ? "Retraso Crítico" : "A tiempo",
      'alerta_atraso': alerta
    }, where: 'id = ?', whereArgs: [proyectoId]);
  }

  // --- MÉTODOS CRUD PROYECTOS ---

  Future<int> insertarProyecto(Map<String, dynamic> datos) async {
    final db = await instance.database;
    var raw = Map<String, dynamic>.from(datos);
    if (raw['fecha_inicio'] != null && raw['plazo'] != null) {
      raw['fecha_final'] = _calcularFechaFinal(raw['fecha_inicio'], raw['plazo']);
      raw['saldo'] = raw['monto_total'];
    }
    return await db.insert('proyectos', raw);
  }

  Future<int> actualizarProyecto(int id, Map<String, dynamic> datos) async {
    final db = await instance.database;
    var raw = Map<String, dynamic>.from(datos);
    if (raw['fecha_inicio'] != null && raw['plazo'] != null) {
      raw['fecha_final'] = _calcularFechaFinal(raw['fecha_inicio'], raw['plazo']);
    }
    int res = await db.update('proyectos', raw, where: 'id = ?', whereArgs: [id]);
    await _auditarProyecto(id);
    return res;
  }

  Future<List<Map<String, dynamic>>> obtenerProyectos() async {
    final db = await instance.database;
    return await db.query('proyectos', orderBy: 'alerta_atraso DESC, id DESC');
  }

  // --- MÉTODOS CRUD HITOS / RUBROS ---

  Future<int> insertarHito(Map<String, dynamic> datos, int proyectoId) async {
    final db = await instance.database;
    var raw = Map<String, dynamic>.from(datos);
    if (raw['fecha_inicio'] != null && raw['plazo'] != null) {
      raw['fecha_fin'] = _calcularFechaFinal(raw['fecha_inicio'], raw['plazo']);
    }
    raw['total'] = (raw['cantidad'] ?? 0) * (raw['precio_unitario'] ?? 0);
    int id = await db.insert('hitos', raw);
    await _auditarProyecto(proyectoId);
    return id;
  }

  Future<int> actualizarHito(int id, Map<String, dynamic> datos, int proyectoId) async {
    final db = await instance.database;
    var raw = Map<String, dynamic>.from(datos);
    raw['total'] = (raw['cantidad'] ?? 0) * (raw['precio_unitario'] ?? 0);
    if (raw['fecha_inicio'] != null && raw['plazo'] != null) {
      raw['fecha_fin'] = _calcularFechaFinal(raw['fecha_inicio'], raw['plazo']);
    }
    int res = await db.update('hitos', raw, where: 'id = ?', whereArgs: [id]);
    await _auditarProyecto(proyectoId);
    return res;
  }

  Future<void> marcarCumplimientoHito(int hitoId, int valor, int proyectoId) async {
    final db = await instance.database;
    await db.update('hitos', {'cumplido': valor}, where: 'id = ?', whereArgs: [hitoId]);
    await _auditarProyecto(proyectoId);
  }

  // --- CONSULTAS Y GIS ---

  Future<List<Map<String, dynamic>>> obtenerGruposPorProyecto(int pId) async =>
      await (await database).query('hitos_grupos', where: 'proyecto_id = ?', whereArgs: [pId]);

  Future<List<Map<String, dynamic>>> obtenerHitosPorGrupo(int gId) async =>
      await (await database).query('hitos', where: 'grupo_id = ?', whereArgs: [gId]);

  Future<List<Map<String, dynamic>>> obtenerGISPorHito(int hitoId) async =>
      await (await database).query('geografias', where: 'hito_id = ?', whereArgs: [hitoId]);

  Future<int> insertarGeografia(Map<String, dynamic> datos) async =>
      await (await database).insert('geografias', datos);

  Future<int> consultarConteo(String tabla, String where, List<dynamic> args) async {
    final db = await instance.database;
    var res = await db.rawQuery('SELECT COUNT(*) as total FROM $tabla WHERE $where', args);
    return Sqflite.firstIntValue(res) ?? 0;
  }

  Future<int> eliminar(String tabla, int id, {int? proyectoId}) async {
    final db = await instance.database;
    int res = await db.delete(tabla, where: 'id = ?', whereArgs: [id]);
    if (proyectoId != null) await _auditarProyecto(proyectoId);
    return res;
  }

// --- LÓGICA DE SINCRONIZACIÓN BIDIRECCIONAL ---

  Future<void> insertarOActualizarDesdeOdoo(Map<String, dynamic> proyOdoo) async {
    final db = await instance.database;

    // 1. Verificar si el proyecto ya existe localmente
    // Odoo nos devuelve el 'id' que nosotros le enviamos originalmente como 'external_id'
    int? localId = proyOdoo['id'];

    // Preparar datos del proyecto para SQLite
    Map<String, dynamic> proyectoData = {
      'nombre': proyOdoo['nombre'],
      'contratista': proyOdoo['contratista'],
      'monto_total': proyOdoo['monto_total'],
      'fecha_inicio': proyOdoo['fecha_inicio'],
      // Agregamos un campo opcional para saber que viene de Odoo
      'estado_sistema': 'Sincronizado',
    };

    int proyectoId;

    // Intentamos buscar por ID local o por Nombre
    List<Map> existente = await db.query('proyectos', where: 'id = ?', whereArgs: [localId]);

    if (existente.isNotEmpty) {
      proyectoId = localId!;
      await db.update('proyectos', proyectoData, where: 'id = ?', whereArgs: [proyectoId]);
    } else {
      // Si no existe (fue creado en Odoo Web), lo insertamos
      proyectoId = await db.insert('proyectos', proyectoData);
    }

    // 2. PROCESAR GRUPOS E HITOS (Jerarquía)
    if (proyOdoo['grupos'] != null) {
      for (var g in proyOdoo['grupos']) {

        // Insertar o buscar Grupo
        int grupoId;
        List<Map> grupoExistente = await db.query('hitos_grupos',
            where: 'nombre = ? AND proyecto_id = ?',
            whereArgs: [g['nombre'], proyectoId]);

        if (grupoExistente.isNotEmpty) {
          grupoId = grupoExistente.first['id'];
        } else {
          grupoId = await db.insert('hitos_grupos', {
            'nombre': g['nombre'],
            'proyecto_id': proyectoId
          });
        }

        // Procesar Hitos del Grupo
        if (g['hitos'] != null) {
          for (var h in g['hitos']) {
            Map<String, dynamic> hitoData = {
              'grupo_id': grupoId,
              'rubro': h['rubro'],
              'descripcion': h['descripcion'],
              'cantidad': h['cantidad'],
              'precio_unitario': h['precio_unitario'],
              'total': (h['cantidad'] ?? 0.0) * (h['precio_unitario'] ?? 0.0),
              'fecha_inicio': h['fecha_inicio'],
              'estado': 'Sincronizado'
            };

            // Buscar si el hito existe por rubro y descripción en ese grupo
            List<Map> hitoExistente = await db.query('hitos',
                where: 'rubro = ? AND grupo_id = ?',
                whereArgs: [h['rubro'], grupoId]);

            if (hitoExistente.isNotEmpty) {
              await db.update('hitos', hitoData, where: 'id = ?', whereArgs: [hitoExistente.first['id']]);
            } else {
              await db.insert('hitos', hitoData);
            }
          }
        }
      }
    }
  }

// FIN DE LA FUNCION





}
