import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:io';
import 'package:permission_handler/permission_handler.dart';
import '../../data/database_helper.dart';
import '../../data/excel_service.dart';
import '../../data/excel_export_service.dart';

class ProjectListScreen extends StatefulWidget {
  const ProjectListScreen({super.key});

  @override
  State<ProjectListScreen> createState() => _ProjectListScreenState();
}

class _ProjectListScreenState extends State<ProjectListScreen> {
  List<Map<String, dynamic>> _proyectos = [];
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _cargarPortafolio();
  }

  void _cargarPortafolio() async {
    final res = await DatabaseHelper.instance.obtenerProyectos();
    setState(() => _proyectos = res);
  }

  // --- LÓGICA DE EXPORTACIÓN (CORREGIDA PARA ERROR NULL) ---
  Future<void> _ejecutarExportacion() async {
    if (_proyectos.isEmpty) {
      _msg("⚠️ No hay datos para exportar.");
      return;
    }
    setState(() => _isExporting = true);
    _msg("🚀 Generando reporte fiscal consolidado...");
    try {
      // Se utiliza await para evitar que el proceso se pierda y cause Null errores
      await ExcelExportService.exportarTodoElPortafolio();
    } catch (e) {
      _msg("❌ Error al exportar: $e");
    } finally {
      setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        leading: const Icon(Icons.inventory_2_rounded, color: Colors.white),
        title: Text("Portafolio de Obras",
            style: GoogleFonts.poppins(fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 1.1)),
        automaticallyImplyLeading: false,
        actions: [IconButton(onPressed: _cargarPortafolio, icon: const Icon(Icons.sync))],
      ),
      body: _proyectos.isEmpty
          ? const Center(child: Text("Sin registros en el sistema"))
          : ListView.builder(
        padding: const EdgeInsets.only(top: 10, bottom: 100),
        itemCount: _proyectos.length,
        itemBuilder: (context, index) => _buildProyectoCard(_proyectos[index]),
      ),
      bottomNavigationBar: _buildBottomMasterMenu(),
    );
  }

  // --- 1. FICHA DEL PROYECTO (Con Indicadores Financieros) ---
  Widget _buildProyectoCard(Map<String, dynamic> p) {
    bool enPeligro = p['alerta_atraso'] == 1;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(25),
        border: enPeligro ? Border.all(color: Colors.red.shade400, width: 2) : null,
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)],
      ),
      child: ExpansionTile(
        title: Text(p['nombre'].toString().toUpperCase(), style: GoogleFonts.poppins(fontWeight: FontWeight.w800, fontSize: 13)),
        subtitle: _buildStatusHeader(p),
        children: [
          _buildFinancialAuditPanel(p), // INDICADORES: POA, DEVENGADO, SALDO
          _buildProjectActions(p),       // BOTONES: EDITAR FICHA, NUEVO GRUPO
          _buildGruposSection(p['id']),  // NIVEL 2: GRUPOS
          const SizedBox(height: 15),
        ],
      ),
    );
  }

  Widget _buildStatusHeader(Map<String, dynamic> p) {
    bool danger = p['alerta_atraso'] == 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 5),
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: danger ? Colors.red : Colors.teal, borderRadius: BorderRadius.circular(8)),
            child: Text(danger ? "⚠️ EN PELIGRO" : "✅ A TIEMPO", style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 8),
          Text("Avance: ${p['porcentaje_avance'].toInt()}%", style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
        ]),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: (p['porcentaje_avance'] as double) / 100,
          minHeight: 5, color: danger ? Colors.red : Colors.teal,
          backgroundColor: Colors.grey.shade200,
        ),
      ],
    );
  }

  Widget _buildFinancialAuditPanel(Map<String, dynamic> p) {
    return Container(
      padding: const EdgeInsets.all(15), color: const Color(0xFFF1F5F9),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        _metric("MONTO", "\$${p['monto_total'].toStringAsFixed(0)}"),
        _metric("DEVENGADO", "\$${p['presupuesto_devengado'].toStringAsFixed(0)}"),
        _metric("SALDO", "\$${p['saldo'].toStringAsFixed(0)}"),
        _metric("AVANCE", "${p['porcentaje_avance'].toInt()}%"),
      ]),
    );
  }

  Widget _metric(String l, String v) => Column(children: [
    Text(l, style: const TextStyle(fontSize: 8, color: Colors.blueGrey, fontWeight: FontWeight.bold)),
    Text(v, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF1E293B)))
  ]);

  // --- BOTONES DE EDICIÓN Y CREACIÓN DE PROYECTO ---
  Widget _buildProjectActions(Map<String, dynamic> p) {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Row(children: [
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E293B)),
            onPressed: () => _dialogGrupo(p['id']),
            icon: const Icon(Icons.add_box_outlined, color: Colors.white, size: 18),
            label: const Text("AGREGAR CAPÍTULO", style: TextStyle(color: Colors.white, fontSize: 10)),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(
          onPressed: () => Navigator.pushNamed(context, '/form_proyecto', arguments: p).then((_) => _cargarPortafolio()),
          icon: const Icon(Icons.edit_note_rounded, color: Color(0xFF1E293B)),
        )
      ]),
    );
  }

  // --- 2. SECCIÓN DE GRUPOS (Edición y Creación de Hitos) ---
  Widget _buildGruposSection(int proyectoId) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: DatabaseHelper.instance.obtenerGruposPorProyecto(proyectoId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox();
        return Column(
          children: snapshot.data!.map((g) => Column(children: [
            Container(
              width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: const Color(0xFFE2E8F0),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Expanded(child: Text(g['nombre'].toString().toUpperCase(),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 10, color: Color(0xFF334155)))),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(icon: const Icon(Icons.edit, size: 16), onPressed: () => _dialogGrupo(proyectoId, existing: g)),
                  IconButton(icon: const Icon(Icons.add_circle, size: 20, color: Color(0xFF1E293B)),
                      onPressed: () => Navigator.pushNamed(context, '/form_hito',
                          arguments: {'grupo_id': g['id'], 'proyecto_id': proyectoId}).then((_) => _cargarPortafolio())),
                ]),
              ]),
            ),
            _buildRubrosList(g['id'], proyectoId),
          ])).toList(),
        );
      },
    );
  }

  // --- 3. LISTA DE RUBROS (Edición de Rubros) ---
  Widget _buildRubrosList(int grupoId, int proyectoId) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: DatabaseHelper.instance.obtenerHitosPorGrupo(grupoId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox();
        return Column(
          children: snapshot.data!.map((rubro) => ListTile(
            dense: true,
            leading: Checkbox(
              value: rubro['cumplido'] == 1,
              activeColor: Colors.teal,
              onChanged: (val) async {
                await DatabaseHelper.instance.marcarCumplimientoHito(rubro['id'], val! ? 1 : 0, proyectoId);
                _cargarPortafolio();
              },
            ),
            title: Text(rubro['descripcion'], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
            subtitle: Text("Cant: ${rubro['cantidad']} ${rubro['unidad']} | \$${rubro['precio_unitario']}"),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(icon: const Icon(Icons.edit_square, size: 18, color: Colors.blueGrey),
                  onPressed: () => Navigator.pushNamed(context, '/form_hito', arguments: {...rubro, 'proyecto_id': proyectoId}).then((_) => _cargarPortafolio())),
              IconButton(icon: const Icon(Icons.map_rounded, color: Colors.teal, size: 22),
                  onPressed: () => Navigator.pushNamed(context, '/mapa', arguments: rubro['id'])),
            ]),
          )).toList(),
        );
      },
    );
  }

  // --- 4. PIE DE PÁGINA (Importar / Exportar / Inicio) ---
  Widget _buildBottomMasterMenu() {
    return BottomAppBar(
      color: const Color(0xFF1E293B),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        _barBtn(Icons.home_max_rounded, "Inicio", () => Navigator.pushReplacementNamed(context, '/')),
        _barBtn(Icons.file_open_outlined, "Importar", () => _importarRubros()),
        _barBtn(Icons.ios_share_rounded, "Exportar", () async => await _ejecutarExportacion()),
      ]),
    );
  }

  Widget _barBtn(IconData i, String l, VoidCallback t) => InkWell(
    onTap: t,
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(i, color: Colors.white, size: 24),
      Text(l, style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold))
    ]),
  );

  // --- DIÁLOGOS Y UTILIDADES ---
  void _dialogGrupo(int pId, {Map<String, dynamic>? existing}) {
    final c = TextEditingController(text: existing != null ? existing['nombre'] : "");
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text(existing == null ? "Nuevo Capítulo" : "Editar Capítulo"),
      content: TextField(controller: c, decoration: const InputDecoration(hintText: "Nombre")),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("CANCELAR")),
        ElevatedButton(onPressed: () async {
          final db = await DatabaseHelper.instance.database;
          if (existing == null) await db.insert('hitos_grupos', {'proyecto_id': pId, 'nombre': c.text});
          else await db.update('hitos_grupos', {'nombre': c.text}, where: 'id = ?', whereArgs: [existing['id']]);
          Navigator.pop(ctx); _cargarPortafolio();
        }, child: const Text("GUARDAR")),
      ],
    ));
  }


  // --- FUNCIÓN MAESTRA DE IMPORTACIÓN ---
  Future<void> _importarRubros() async {
    if (_proyectos.isEmpty) {
      _msg("⚠️ Cree un proyecto antes de importar rubros");
      return;
    }

    int? proyectoSeleccionado;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        title: const Text("Importar a Proyecto:", style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: _proyectos.length,
            itemBuilder: (c, i) => ListTile(
              leading: const Icon(Icons.apartment, color: Color(0xFF1E293B)),
              title: Text(_proyectos[i]['nombre'], style: const TextStyle(fontSize: 12)),
              onTap: () {
                proyectoSeleccionado = _proyectos[i]['id'];
                Navigator.pop(ctx);
              },
            ),
          ),
        ),
      ),
    );

    if (proyectoSeleccionado == null) return;

    // Gestión de Permisos Android 11-14
    var status = await Permission.manageExternalStorage.request();
    if (!status.isGranted) status = await Permission.storage.request();

    if (status.isGranted) {
      _abrirExploradorDinamicamente('/storage/emulated/0', proyectoSeleccionado!);
    } else {
      _msg("❌ Permiso denegado. Active el acceso a archivos en configuración.");
    }
  }

  void _abrirExploradorDinamicamente(String path, int proyectoId) async {
    final directory = Directory(path);
    List<FileSystemEntity> entities = [];
    try {
      entities = directory.listSync();
    } catch (e) {
      _msg("Acceso restringido a esta carpeta");
      return;
    }

    List<FileSystemEntity> filtered = entities.where((f) {
      final name = f.path.split('/').last;
      if (name.startsWith('.')) return false;
      if (FileSystemEntity.isDirectorySync(f.path)) return true;
      final String pLower = f.path.toLowerCase();
      //return pLower.endsWith('.xlsx') || pLower.endsWith('.xls');
      return pLower.endsWith('.xlsx');
    }).toList();

    filtered.sort((a, b) {
      bool aDir = FileSystemEntity.isDirectorySync(a.path);
      bool bDir = FileSystemEntity.isDirectorySync(b.path);
      if (aDir && !bDir) return -1;
      if (!aDir && bDir) return 1;
      return a.path.toLowerCase().compareTo(b.path.toLowerCase());
    });

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.8,
        maxChildSize: 0.95,
        builder: (_, scrollController) => Container(
          decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
              const SizedBox(height: 15),
              Text("Seleccionar Presupuesto", style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 16)),
              Text(path.replaceFirst('/storage/emulated/0', 'Raíz'), style: const TextStyle(fontSize: 10, color: Colors.blueGrey)),
              const Divider(),
              if (path != '/storage/emulated/0')
                ListTile(
                  leading: const Icon(Icons.arrow_back_ios_new, size: 18),
                  title: const Text("Regresar", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  onTap: () { Navigator.pop(ctx); _abrirExploradorDinamicamente(directory.parent.path, proyectoId); },
                ),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: filtered.length,
                  itemBuilder: (c, i) {
                    final item = filtered[i];
                    bool isDir = FileSystemEntity.isDirectorySync(item.path);
                    String name = item.path.split('/').last;
                    return ListTile(
                      leading: Icon(isDir ? Icons.folder : Icons.table_chart, color: isDir ? Colors.amber : Colors.green),
                      title: Text(name, style: TextStyle(fontSize: 12, fontWeight: isDir ? FontWeight.bold : FontWeight.normal)),
                      onTap: () async {
                        if (isDir) {
                          Navigator.pop(ctx);
                          _abrirExploradorDinamicamente(item.path, proyectoId);
                        } else {
                          Navigator.pop(ctx);
                          _msg("⚙️ Procesando archivo...");
                          bool ok = await ExcelImportService.importarPresupuesto(item.path, proyectoId);
                          if (ok) { _cargarPortafolio(); _msg("✅ Importación Exitosa"); }
                          else { _msg("❌ Error al procesar estructura de Excel"); }
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }



  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t), behavior: SnackBarBehavior.floating));
}
