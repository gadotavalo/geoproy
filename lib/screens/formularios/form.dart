import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart'; // Motor Google
import 'dart:convert';
import '../../data/database_helper.dart';

class FormularioObra extends StatefulWidget {
  final dynamic arguments;
  const FormularioObra({super.key, this.arguments});

  @override
  State<FormularioObra> createState() => _FormularioObraState();
}

class _FormularioObraState extends State<FormularioObra> {
  final _formKey = GlobalKey<FormState>();

  // --- CONTROLADORES PROYECTO ---
  final _nomCtrl = TextEditingController();
  final _inicioCtrl = TextEditingController();
  final _plazoCtrl = TextEditingController();
  final _contCtrl = TextEditingController();
  final _admCtrl = TextEditingController();
  final _socialCtrl = TextEditingController();
  final _montoCtrl = TextEditingController();
  final _cantonCtrl = TextEditingController(text: "OTAVALO");
  final _parroquiaCtrl = TextEditingController();
  final _barrioCtrl = TextEditingController();
  final _obsCtrl = TextEditingController();

  // Coordenadas Maestras (Defecto Otavalo)
  LatLng _selectedLocation = const LatLng(0.2268062, -78.2629038);
  String _coordLabel = "0.2268, -78.2629 (Por defecto)";

  // --- CONTROLADORES HITO ---
  final _rubroNumCtrl = TextEditingController();
  final _unidadCtrl = TextEditingController();
  final _cantidadCtrl = TextEditingController();
  final _precioUnitCtrl = TextEditingController();

  String _categoria = 'VIA', _prioridad = 'MEDIA';
  bool _isEditing = false, _isHito = false;

  int _plazoMaximoProyecto = 0; // Nueva variable de control

  @override
  void initState() {
    super.initState();
    _procesarContexto();
  }


  void _procesarContexto() async {
    final args = widget.arguments;
    if (args is Map<String, dynamic>) {
      _isHito = args.containsKey('grupo_id');

      // --- SOLUCIÓN: Si es un hito, cargamos el plazo del proyecto SIEMPRE ---
      if (_isHito) {
        final db = await DatabaseHelper.instance.database;
        final List<Map<String, dynamic>> p = await db.query(
            'proyectos',
            where: 'id = ?',
            whereArgs: [args['proyecto_id']]
        );
        if (p.isNotEmpty) {
          // Asignamos el plazo máximo antes de cualquier otra cosa
          _plazoMaximoProyecto = p.first['plazo'] as int;
        }
      }

      // 1. CASO EDICIÓN
      if (args.containsKey('id')) {
        _isEditing = true;
        if (!_isHito) {
          // ... (Tu lógica de carga de Proyecto se mantiene igual)
          _nomCtrl.text = (args['nombre'] ?? "").toString();
          _contCtrl.text = (args['contratista'] ?? "").toString();
          _montoCtrl.text = (args['monto_total'] ?? 0).toString();
          _plazoCtrl.text = (args['plazo'] ?? 0).toString();
          _inicioCtrl.text = (args['fecha_inicio'] ?? "").toString();
          _admCtrl.text = (args['administrador_contrato'] ?? "").toString();
          _socialCtrl.text = (args['contacto_comunidad'] ?? "").toString();
          _cantonCtrl.text = (args['canton'] ?? "OTAVALO").toString();
          _parroquiaCtrl.text = (args['parroquia'] ?? "").toString();
          _barrioCtrl.text = (args['barrio'] ?? "").toString();
          _obsCtrl.text = (args['observacion'] ?? "").toString();
          _categoria = args['categoria_obra'] ?? 'VIA';
          _prioridad = args['prioridad'] ?? 'MEDIA';
          if (args['coordenadas_maestras'] != null) {
            var decoded = jsonDecode(args['coordenadas_maestras']);
            _selectedLocation = LatLng(decoded['lat'], decoded['lng']);
            _coordLabel = "${_selectedLocation.latitude.toStringAsFixed(6)}, ${_selectedLocation.longitude.toStringAsFixed(6)}";
          }
        } else {
          // CARGA DE DATOS DE HITO AL EDITAR
          setState(() {
            _rubroNumCtrl.text = (args['rubro'] ?? "").toString();
            _nomCtrl.text = (args['descripcion'] ?? "").toString();
            _unidadCtrl.text = (args['unidad'] ?? "").toString();
            _cantidadCtrl.text = (args['cantidad'] ?? 0).toString();
            _precioUnitCtrl.text = (args['precio_unitario'] ?? 0).toString();
            _plazoCtrl.text = (args['plazo'] ?? 0).toString();
            _inicioCtrl.text = (args['fecha_inicio'] ?? "").toString();
          });
        }
      }
      // 2. CASO NUEVO HITO
      else if (_isHito) {
        // Como ya consultamos el proyecto arriba, solo asignamos los valores por defecto
        final db = await DatabaseHelper.instance.database;
        final List<Map<String, dynamic>> p = await db.query('proyectos', where: 'id = ?', whereArgs: [args['proyecto_id']]);
        if (p.isNotEmpty) {
          setState(() {
            _inicioCtrl.text = p.first['fecha_inicio'];
            _plazoCtrl.text = _plazoMaximoProyecto.toString();
          });
        }
        /*
        setState(() {
          final db = DatabaseHelper.instance; // Solo para herencia de fechas si es necesario
          // Aquí puedes usar una variable local si p.isNotEmpty fue exitoso arriba
          // O simplemente:
          _plazoCtrl.text = _plazoMaximoProyecto.toString();
          // Nota: Asegúrate de que la fecha de inicio también se herede aquí
          _inicioCtrl.text = (args['fecha_inicio'] ?? "").toString();
        });
        */

      }
    } else {
      _inicioCtrl.text = DateFormat('yyyy-MM-dd').format(DateTime.now());
    }
  }


  // --- LÓGICA UBICACIÓN ---
  // --- LÓGICA GPS MEJORADA CON COORDENADAS POR DEFECTO ---
  Future<void> _obtenerGPS() async {
    bool serviceEnabled;
    LocationPermission permission;

    // Coordenadas por defecto: Otavalo
    const double defLat = 0.2268062;
    const double defLng = -78.2629038;

    _msg("📍 Localizando dispositivo...");

    try {
      // 1. Verificar si el GPS está encendido
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _asignarCoordenadas(defLat, defLng, "0.2268, -78.2629 (GPS Apagado)");
        return;
      }

      // 2. Verificar permisos
      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _asignarCoordenadas(defLat, defLng, "0.2268, -78.2629 (Sin Permiso)");
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _asignarCoordenadas(defLat, defLng, "0.2268, -78.2629 (Permiso Bloqueado)");
        return;
      }

      // 3. Obtener posición real
      Position pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high
      );

      _asignarCoordenadas(pos.latitude, pos.longitude,
          "${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}");

    } catch (e) {
      // 4. En caso de cualquier error técnico, usar valores por defecto
      _asignarCoordenadas(defLat, defLng, "0.2268, -78.2629 (Error técnico)");
    }
  }

  // Función auxiliar para actualizar el estado visual y del mapa
  void _asignarCoordenadas(double lat, double lng, String label) {
    setState(() {
      _selectedLocation = LatLng(lat, lng);
      _coordLabel = label;
    });
    _msg(lat == 0.2268062 ? "⚠️ Usando ubicación por defecto" : "✅ Ubicación capturada");
  }


  void _seleccionarEnMapa() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Seleccione el punto de obra", style: TextStyle(fontSize: 14)),
        content: SizedBox(
          width: double.maxFinite,
          height: 400,
          child: GoogleMap(
            initialCameraPosition: CameraPosition(target: _selectedLocation, zoom: 14),
            onTap: (LatLng point) {
              setState(() {
                _selectedLocation = point;
                _coordLabel = "${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}";
              });
              Navigator.pop(ctx);
              _msg("📍 Ubicación asignada por mapa");
            },
            markers: { Marker(markerId: const MarkerId("sel"), position: _selectedLocation) },
          ),
        ),
      ),
    );
  }

  void _guardar() async {
    if (_formKey.currentState!.validate()) {
      final db = DatabaseHelper.instance;
      final args = widget.arguments;

      if (_isHito) {
        Map<String, dynamic> data = {
          'grupo_id': args['grupo_id'], 'rubro': _rubroNumCtrl.text, 'descripcion': _nomCtrl.text,
          'unidad': _unidadCtrl.text, 'cantidad': double.parse(_cantidadCtrl.text),
          'precio_unitario': double.parse(_precioUnitCtrl.text), 'fecha_inicio': _inicioCtrl.text, 'plazo': int.parse(_plazoCtrl.text),
        };
        if (_isEditing) await db.actualizarHito(args['id'], data, args['proyecto_id']);
        else await db.insertarHito(data, args['proyecto_id']);
      } else {
        Map<String, dynamic> data = {
          'nombre': _nomCtrl.text, 'contratista': _contCtrl.text, 'monto_total': double.parse(_montoCtrl.text),
          'plazo': int.parse(_plazoCtrl.text), 'fecha_inicio': _inicioCtrl.text,
          'administrador_contrato': _admCtrl.text, 'contacto_comunidad': _socialCtrl.text,
          'prioridad': _prioridad, 'categoria_obra': _categoria, 'canton': _cantonCtrl.text,
          'parroquia': _parroquiaCtrl.text, 'barrio': _barrioCtrl.text, 'observacion': _obsCtrl.text,
          'coordenadas_maestras': jsonEncode({"lat": _selectedLocation.latitude, "lng": _selectedLocation.longitude})
        };
        if (_isEditing) await db.actualizarProyecto(args['id'], data);
        else await db.insertarProyecto(data);
      }
      Navigator.pop(context, true);
    }
  }


  // Modifica tu función de selección de fecha así:
  Future<void> _seleccionarFecha(BuildContext context, TextEditingController controller) async {
    DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );

    if (picked != null) {
      setState(() {
        // Formato ISO 8601: AAAA-MM-DD (Exactamente lo que Odoo espera)
        controller.text = "${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}";
      });
    }
  }




  @override
  Widget build(BuildContext context) {
    String titulo = _isHito ? (_isEditing ? "Editar Hito" : "Nuevo Hito") : (_isEditing ? "Ficha de Proyecto" : "Nueva Obra");
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(title: Text(titulo)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (!_isHito) ..._buildProyectoUI(),
            if (_isHito) ..._buildHitoUI(),
            const SizedBox(height: 30),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E293B),
                minimumSize: const Size(double.infinity, 60),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              ),
              onPressed: _guardar,
              child: const Text("GUARDAR REGISTRO", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildProyectoUI() {
    return [
      _sectionHeader("Geolocalización Maestra"),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.grey.shade200)),
        child: Column(children: [
          Text("Ubicación: $_coordLabel", style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.indigo)),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            ElevatedButton.icon(onPressed: _obtenerGPS, icon: const Icon(Icons.gps_fixed, size: 16), label: const Text("GPS")),
            ElevatedButton.icon(onPressed: _seleccionarEnMapa, icon: const Icon(Icons.map, size: 16), label: const Text("MAPA")),
          ])
        ]),
      ),
      _sectionHeader("Identificación"),
      _input(_nomCtrl, "Nombre del Proyecto", Icons.work, required: true),
      _input(_contCtrl, "Contratista", Icons.engineering, required: true),
      _dropdown(['VIA', 'AREA', 'PUNTO'], _categoria, "Tipo", (v) => setState(() => _categoria = v!)),
      _sectionHeader("Social y Admin (Opcional)"),
      _input(_admCtrl, "Administrador de Contrato", Icons.person, required: false),
      _input(_socialCtrl, "Contacto Comunidad", Icons.people, required: false),
      _input(_obsCtrl, "Observaciones", Icons.comment, required: false, maxLines: 2),
      _sectionHeader("Ubicación"),
      Row(children: [
        Expanded(child: _input(_cantonCtrl, "Cantón", Icons.map, required: true)),
        const SizedBox(width: 10),
        Expanded(child: _input(_parroquiaCtrl, "Parroquia", Icons.location_city, required: true)),
      ]),
      _input(_barrioCtrl, "Barrio", Icons.home, required: true),
      _sectionHeader("Presupuesto"),
      Row(children: [
        Expanded(child: _input(_montoCtrl, "Monto \$", Icons.payments, isNum: true, required: true)),
        const SizedBox(width: 10),
        Expanded(child: _input(_plazoCtrl, "Plazo (Días)", Icons.timer, isNum: true, required: true)),
      ]),
      _input(_inicioCtrl, "Fecha Inicio (AAAA-MM-DD)", Icons.calendar_today, required: true, isDate: true),
    ];
  }

  List<Widget> _buildHitoUI() {
    return [
      _sectionHeader("Detalle del hito"),
      _input(_rubroNumCtrl, "Cód. hito", Icons.numbers, required: true),
      _input(_nomCtrl, "Descripción", Icons.description, required: true),
      Row(children: [
        Expanded(child: _input(_unidadCtrl, "Unidad", Icons.straighten, required: true)),
        const SizedBox(width: 10),
        Expanded(child: _input(_cantidadCtrl, "Cantidad", Icons.add_chart, isNum: true, required: true)),
      ]),
      _input(_precioUnitCtrl, "Precio Unitario \$", Icons.monetization_on, isNum: true, required: true),
      _sectionHeader("Cronograma del Hito"),
      _input(_inicioCtrl, "Fecha Inicio", Icons.calendar_today, required: true, isDate: true),
      _input(_plazoCtrl, "Plazo (Días)", Icons.timer, isNum: true, required: true, isPlazoHito: true),
    ];
  }

  // --- WIDGETS AUXILIARES ---
  Widget _sectionHeader(String t) => Padding(padding: const EdgeInsets.only(top: 20, bottom: 8), child: Text(t.toUpperCase(), style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.blueGrey)));
  //Widget _input(TextEditingController c, String l, IconData i, {bool isNum = false, int maxLines = 1, required bool required}) => Padding(padding: const EdgeInsets.only(bottom: 12), child: TextFormField(controller: c, maxLines: maxLines, keyboardType: isNum ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text, decoration: InputDecoration(labelText: l, prefixIcon: Icon(i, size: 20), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), validator: (v) => (required && (v == null || v.isEmpty)) ? "Obligatorio" : null));

  Widget _input(TextEditingController c, String l, IconData i, {
      bool isNum = false,
      bool isDate = false, // <--- NUEO PARÁMETRO
      int maxLines = 1,
      required bool required,
      bool isPlazoHito = false // Nuevo parámetro opcional
    }) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
            controller: c,
            maxLines: maxLines,
            readOnly: isDate, // <--- IMPORTANTE: Evita que salga el teclado si es fecha
            onTap: isDate ? () => _seleccionarFecha(context, c) : null, // <--- Abre el calendario
            keyboardType: isNum ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
            decoration: InputDecoration(
              labelText: l,
              prefixIcon: Icon(i, size: 20),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              // Agregamos un texto de ayuda si es el campo de plazo
              helperText: isPlazoHito ? "Rango permitido: 1 a $_plazoMaximoProyecto días" : null,
            ),
            validator: (v) {
              if (required && (v == null || v.isEmpty)) return "Obligatorio";

              // LÓGICA DE VALIDACIÓN DE PLAZO
              if (isPlazoHito && v != null && v.isNotEmpty) {
                int? dias = int.tryParse(v);
                if (dias == null) return "Número inválido";
                if (dias > _plazoMaximoProyecto) {
                  return "⚠️ Excede el plazo del proyecto ($_plazoMaximoProyecto)";
                }
              }
              return null;
            }
        )
    );





  Widget _dropdown(List<String> items, String val, String l, Function(String?) onChanged) => Padding(padding: const EdgeInsets.only(bottom: 12), child: DropdownButtonFormField<String>(value: val, decoration: InputDecoration(labelText: l, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), items: items.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: onChanged));
  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t), behavior: SnackBarBehavior.floating));
}
