import 'dart:io';
import 'package:excel/excel.dart';
import 'database_helper.dart';

class ExcelImportService {
  /// Importación base de presupuestos desde archivos .xlsx con validación de filas vacías
  static Future<bool> importarPresupuesto(String filePath, int proyectoId) async {
    try {
      // 1. Leer el archivo físico y decodificar bytes
      var bytes = File(filePath).readAsBytesSync();
      var excel = Excel.decodeBytes(bytes);
      final db = DatabaseHelper.instance;

      // 2. Iterar por cada hoja del libro de Excel
      for (var table in excel.tables.keys) {
        int? currentGrupoId;
        var rows = excel.tables[table]!.rows;

        for (var row in rows) {
          // --- NUEVA VALIDACIÓN: FILAS COMPLETAMENTE VACÍAS ---
          // Verificamos si al menos una celda de la fila tiene datos reales
          bool filaTieneDatos = row.any((cell) =>
          cell?.value != null && cell!.value.toString().trim().isNotEmpty
          );

          // Si la fila está vacía o row es null, saltamos a la siguiente
          if (row.isEmpty || !filaTieneDatos) continue;
          // ----------------------------------------------------

          // Mapeo básico de columnas (A=0, B=1, C=2, D=3, E=4)
          // Columna B: Descripción | Columna D: Cantidad
          var valDesc = row[1]?.value?.toString().trim();
          var valCant = row[3]?.value?.toString().trim();

          // Ignorar filas de encabezado comunes
          if (valDesc == null || valDesc.toLowerCase() == 'descripcion' || valDesc.toLowerCase() == 'detalle') continue;

          // LÓGICA DE DETECCIÓN:
          // Si no hay cantidad, asumimos que es un Título de Capítulo (Grupo)
          if (valCant == null || valCant.isEmpty) {
            currentGrupoId = await (await db.database).insert('hitos_grupos', {
              'proyecto_id': proyectoId,
              'nombre': valDesc.toUpperCase(),
            });
          }
          // Si hay cantidad, es un Rubro técnico (Hito)
          else {
            double cantidad = double.tryParse(valCant.replaceAll(',', '.')) ?? 0.0;
            double pUnit = double.tryParse(row[4]?.value?.toString().replaceAll(',', '.') ?? '0') ?? 0.0;

            await db.insertarHito({
              'grupo_id': currentGrupoId ?? 1,
              'rubro': row[0]?.value?.toString() ?? '',
              'descripcion': valDesc,
              'unidad': row[2]?.value?.toString() ?? 'und',
              'cantidad': cantidad,
              'precio_unitario': pUnit,
              'total': cantidad * pUnit,
              'fecha_inicio': DateTime.now().toIso8601String().split('T')[0],
              'plazo': 0,
              'estado': 'Inicio',
              'cumplido': 0
            }, proyectoId);
          }
        }
      }
      return true;
    } catch (e) {
      print("Error en Service Excel corregido: $e");
      return false;
    }
  }
}
