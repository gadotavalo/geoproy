import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'database_helper.dart';
import 'package:intl/intl.dart';

class ExcelExportService {
  static Future<void> exportarTodoElPortafolio() async {
    try {
      final db = DatabaseHelper.instance;
      var excel = Excel.createExcel();

      // Nombre de la hoja técnica
      String sheetName = "Reporte_obras";
      excel.rename("Sheet1", sheetName);
      Sheet sheet = excel[sheetName];

      // 1. DEFINICIÓN DE ESTILOS SEGUROS (Sin valores Null)
      var headerStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString("#1E293B"),
        fontColorHex: ExcelColor.fromHexString("#FFFFFF"),
        bold: true,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );

      var groupStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString("#F1F5F9"),
        fontColorHex: ExcelColor.fromHexString("#1E293B"),
        bold: true,
      );

      // 2. ENCABEZADOS
      List<String> headers = [
        "PROYECTO / CAPÍTULO / RUBRO",
        "RUBRO N°",
        "UNIDAD",
        "CANTIDAD",
        "P. UNITARIO",
        "TOTAL",
        "AVANCE %",
        "ESTADO",
        "CUMPLIDO",
        "EVIDENCIA GIS"
      ];

      // Insertar encabezados con estilo manual para evitar errores de puntero
      for (var i = 0; i < headers.length; i++) {
        var cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
        cell.value = TextCellValue(headers[i]);
        cell.cellStyle = headerStyle;
      }

      // 3. EXTRACCIÓN DE DATOS JERÁRQUICOS
      final proyectos = await db.obtenerProyectos();
      int currentRow = 1;

      for (var proy in proyectos) {
        // --- FILA NIVEL 1: PROYECTO ---
        sheet.appendRow([
          TextCellValue("PROYECTO: ${proy['nombre'] ?? 'S/N'}"),
          TextCellValue("-"),
          TextCellValue("-"),
          TextCellValue("-"),
          TextCellValue("-"),
          DoubleCellValue((proy['monto_total'] as num?)?.toDouble() ?? 0.0),
          TextCellValue("${proy['porcentaje_avance']?.toInt() ?? 0}%"),
          TextCellValue(proy['estado_proyecto'] ?? 'Idea'),
          TextCellValue("-"),
          TextCellValue("ADMIN: ${proy['administrador_contrato'] ?? 'No asignado'}"),
        ]);
        currentRow++;

        // --- FILA NIVEL 2: GRUPOS/CAPÍTULOS ---
        final grupos = await db.obtenerGruposPorProyecto(proy['id']);
        for (var grupo in grupos) {
          sheet.appendRow([
            TextCellValue("   [CAP] ${grupo['nombre'] ?? 'Sin nombre'}"),
            TextCellValue(""), TextCellValue(""), TextCellValue(""),
            TextCellValue(""), TextCellValue(""), TextCellValue(""),
            TextCellValue(""), TextCellValue(""), TextCellValue(""),
          ]);

          // Aplicar estilo de grupo a la fila recién creada
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: currentRow)).cellStyle = groupStyle;
          currentRow++;

          // --- FILA NIVEL 3: RUBROS ---
          final hitos = await db.obtenerHitosPorGrupo(grupo['id']);
          for (var h in hitos) {
            sheet.appendRow([
              TextCellValue("      ${h['descripcion'] ?? ''}"),
              TextCellValue(h['rubro'] ?? ""),
              TextCellValue(h['unidad'] ?? ""),
              DoubleCellValue((h['cantidad'] as num?)?.toDouble() ?? 0.0),
              DoubleCellValue((h['precio_unitario'] as num?)?.toDouble() ?? 0.0),
              DoubleCellValue((h['total'] as num?)?.toDouble() ?? 0.0),
              TextCellValue(""),
              TextCellValue(h['estado'] ?? ""),
              TextCellValue(h['cumplido'] == 1 ? "SI" : "NO"),
              TextCellValue(h['fotografia'] != null ? "CON FOTO" : "SIN FOTO"),
            ]);
            currentRow++;

            // --- FILA NIVEL 4: GEOGRAFÍAS GIS ---
            final geos = await db.obtenerGISPorHito(h['id']);
            for (var g in geos) {
              sheet.appendRow([
                TextCellValue("         > GIS: ${g['tipo_geo']?.toUpperCase() ?? ''} - ${g['descripcion'] ?? ''}"),
                TextCellValue(""), TextCellValue(""), TextCellValue(""),
                TextCellValue(""), TextCellValue(""), TextCellValue(""),
                TextCellValue(""), TextCellValue(""),
                TextCellValue("COORDS: ${g['coordenadas'] ?? ''}"),
              ]);
              currentRow++;
            }
          }
        }
        // Espaciador entre proyectos
        sheet.appendRow([TextCellValue("")]);
        currentRow++;
      }

      // 4. GUARDADO Y DISPARO DE COMPARTIR
      var fileBytes = excel.save();
      final directory = await getApplicationDocumentsDirectory();
      String timestamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      String fileName = "Reporte_Obras_$timestamp.xlsx";
      File file = File('${directory.path}/$fileName');

      await file.writeAsBytes(fileBytes!, flush: true);

      // Abrir menú nativo (WhatsApp, Correo, etc.)
      await Share.shareXFiles(
          [XFile(file.path)],
          text: 'Envío de Reporte Jerárquico Geoproy v14\nFecha: ${DateTime.now()}'
      );

    } catch (e) {
      print("ERROR CRÍTICO EN EXPORTACIÓN: $e");
      rethrow; // Lanza el error para que el SnackBar del UI lo capture
    }
  }
}
