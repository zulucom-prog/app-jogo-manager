import 'package:flutter/foundation.dart';

/// Endereço da API.
///
/// Pode ser trocado ao rodar o app:
///   flutter run --dart-define=API_URL=http://192.168.0.10:8080
///
/// Sem isso, usa o padrão de cada plataforma: o emulador Android enxerga
/// o computador como 10.0.2.2; navegador e Windows usam localhost.
String enderecoApi() {
  const definido = String.fromEnvironment('API_URL');
  if (definido.isNotEmpty) return definido;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8080';
  }
  return 'http://localhost:8080';
}
