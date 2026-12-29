import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Pas de réseau, ou service en panne : à réessayer plus tard.
class HorsLigne implements Exception {
  const HorsLigne();
}

/// Requêtes vers les bases ouvertes. Elles demandent de dire qui on est.
class Web {
  static const _qui = 'Sillon/0.2 ( https://github.com/AurelienMendes/lecteur-musique )';

  final _client = HttpClient()
    ..userAgent = _qui
    ..connectionTimeout = const Duration(seconds: 15);

  /// Contenu de la page, ou null si elle n'existe pas.
  Future<Uint8List?> octets(Uri adresse) async {
    try {
      final requete = await _client.getUrl(adresse);
      final reponse = await requete.close().timeout(const Duration(seconds: 30));
      final contenu = BytesBuilder(copy: false);
      await reponse.forEach(contenu.add).timeout(const Duration(seconds: 60));
      if (reponse.statusCode == 200) return contenu.takeBytes();
      // 429 et 5xx : service saturé ; les autres refus sont définitifs.
      if (reponse.statusCode == 429 || reponse.statusCode >= 500) throw const HorsLigne();
      return null;
    } on HorsLigne {
      rethrow;
    } on Exception {
      throw const HorsLigne();
    }
  }

  Future<Object?> json(Uri adresse) async {
    final o = await octets(adresse);
    if (o == null) return null;
    try {
      return jsonDecode(utf8.decode(o));
    } on FormatException {
      throw const HorsLigne();
    }
  }
}
