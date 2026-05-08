import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'database_helper.dart';
import 'config_webservice.dart';

class MyHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (X509Certificate cert, String host, int port) => true;
  }
}

class ApiService {
  final String url = "${AppConfig.baseUrl}/api/sincronizarobras";

  Future<Map<String, dynamic>> sincronizarBidireccional() async {
    try {
      HttpOverrides.global = MyHttpOverrides();
      final dbHelper = DatabaseHelper.instance;

      // 1. Obtener datos locales para SUBIR a Odoo
      final proyectosLocales = await dbHelper.obtenerProyectos();
      final database = await dbHelper.database;

      List<Map<String, dynamic>> payload = [];
      for (var p in proyectosLocales) {
        final grupos = await database.query('hitos_grupos', where: 'proyecto_id = ?', whereArgs: [p['id']]);
        List<Map<String, dynamic>> gruposJSON = [];

        for (var g in grupos) {
          final hitos = await database.query('hitos', where: 'grupo_id = ?', whereArgs: [g['id']]);
          gruposJSON.add({
            'nombre': g['nombre'],
            'hitos': hitos.map((h) => {
              'rubro': h['rubro'],
              'descripcion': h['descripcion'],
              'cantidad': h['cantidad'],
              'precio_unitario': h['precio_unitario'],
              'fecha_inicio': h['fecha_inicio'],
            }).toList()
          });
        }

        payload.add({
          'id': p['id'],
          'nombre': p['nombre'],
          'contratista': p['contratista'],
          'monto_total': p['monto_total'],
          'fecha_inicio': p['fecha_inicio'],
          'canton': p['canton'],
          'grupos': gruposJSON
        });
      }

      // 2. Enviar a Odoo
      final response = await http.post(
        Uri.parse(url),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "jsonrpc": "2.0",
          "method": "call",
          "params": {"data": payload}
        }),
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        final jsonRes = jsonDecode(response.body);

        // Odoo devuelve el resultado dentro de la llave 'result'
        if (jsonRes['result'] != null && jsonRes['result']['status'] == 'success') {
          List<dynamic> dataOdoo = jsonRes['result']['data'];

          for (var item in dataOdoo) {
            await dbHelper.insertarOActualizarDesdeOdoo(item);
          }
          return {"success": true, "message": "Sincronización Exitosa"};
        } else {
          return {"success": false, "message": jsonRes['result']?['message'] ?? "Error desconocido"};
        }
      }
      return {"success": false, "message": "Error de conexión: ${response.statusCode}"};
    } catch (e) {
      return {"success": false, "message": "Error crítico: $e"};
    }
  }



}
