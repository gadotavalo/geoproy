import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'dart:convert';
import '../../data/database_helper.dart';

class MapaProyectosScreen extends StatefulWidget {
  const MapaProyectosScreen({super.key});

  @override
  State<MapaProyectosScreen> createState() => _MapaProyectosScreenState();
}

class _MapaProyectosScreenState extends State<MapaProyectosScreen> {
  GoogleMapController? _mapController;
  MapType _currentMapType = MapType.normal;
  Set<Marker> _markers = {};

  // Posición inicial: Otavalo, Ecuador
  final CameraPosition _initialPoint = const CameraPosition(
    target: LatLng(0.2268062, -78.2629038),
    zoom: 12,
  );

  @override
  void initState() {
    super.initState();
    _cargarProyectosEnMapa();
  }

  /// Recupera todos los proyectos y los dibuja como marcadores interactivos
  Future<void> _cargarProyectosEnMapa() async {
    final db = DatabaseHelper.instance;
    final proyectos = await db.obtenerProyectos();
    Set<Marker> tempMarkers = {};

    for (var p in proyectos) {
      if (p['coordenadas_maestras'] != null && p['coordenadas_maestras'].toString().isNotEmpty) {
        try {
          // Decodificar el JSON guardado en el formulario
          final Map<String, dynamic> coords = jsonDecode(p['coordenadas_maestras']);
          final double lat = coords['lat'];
          final double lng = coords['lng'];

          // Lógica de color: Rojo si hay retraso, Cian si está a tiempo
          final bool esCritico = p['alerta_atraso'] == 1;

          tempMarkers.add(
            Marker(
              markerId: MarkerId(p['id'].toString()),
              position: LatLng(lat, lng),
              icon: BitmapDescriptor.defaultMarkerWithHue(
                  esCritico ? BitmapDescriptor.hueRed : BitmapDescriptor.hueAzure
              ),
              infoWindow: InfoWindow(
                title: p['nombre'],
                snippet: "Avance: ${p['porcentaje_avance'].toInt()}% - ${p['estado_proyecto']}",
                onTap: () {
                  // Navegar a la edición del proyecto al tocar el globo de información
                  Navigator.pushNamed(context, '/form_proyecto', arguments: p)
                      .then((_) => _cargarProyectosEnMapa());
                },
              ),
            ),
          );
        } catch (e) {
          debugPrint("Error procesando coordenadas del proyecto ${p['id']}: $e");
        }
      }
    }

    setState(() {
      _markers = tempMarkers;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Mapeo de Proyectos"),
        actions: [
          // Selector de Capas de Google
          PopupMenuButton<MapType>(
            icon: const Icon(Icons.layers_rounded),
            onSelected: (MapType type) => setState(() => _currentMapType = type),
            itemBuilder: (context) => [
              const PopupMenuItem(value: MapType.normal, child: Text("Normal")),
              const PopupMenuItem(value: MapType.satellite, child: Text("Satélite")),
              const PopupMenuItem(value: MapType.terrain, child: Text("Relieve")),
              const PopupMenuItem(value: MapType.hybrid, child: Text("Híbrido")),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _cargarProyectosEnMapa,
          )
        ],
      ),
      body: GoogleMap(
        initialCameraPosition: _initialPoint,
        mapType: _currentMapType,
        markers: _markers,
        // CORRECCIÓN LÍNEA 100: Uso correcto del controller
        onMapCreated: (GoogleMapController controller) {
          _mapController = controller;
        },
        myLocationEnabled: true,
        myLocationButtonEnabled: true,
        compassEnabled: true,
        zoomControlsEnabled: false, // Opcional: para una vista más limpia
      ),
    );
  }
}
