import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;

/// Pas de réseau, ou service en panne : à réessayer plus tard.
class HorsLigne implements Exception {
  const HorsLigne();
}

class _Sature implements Exception {
  const _Sature();
}

/// Requêtes vers les bases ouvertes. Elles demandent de dire qui on est.
class Web {
  static const _qui = 'Sillon/0.4.1 ( https://github.com/AurelienMendes/lecteur-musique )';

  final _client = HttpClient()
    ..userAgent = _qui
    ..connectionTimeout = const Duration(seconds: 15);

  /// Contenu de la page, ou null si elle n'existe pas. Ces services gratuits sont
  /// souvent saturés quelques secondes : on insiste un peu.
  Future<Uint8List?> octets(Uri adresse) async {
    for (final pause in const [3, 8, 20]) {
      try {
        return await _essayer(adresse);
      } on _Sature {
        await Future<void>.delayed(Duration(seconds: pause));
      }
    }
    try {
      return await _essayer(adresse);
    } on _Sature {
      throw const HorsLigne();
    }
  }

  Future<Uint8List?> _essayer(Uri adresse) async {
    try {
      final requete = await _client.getUrl(adresse);
      final reponse = await requete.close().timeout(const Duration(seconds: 30));
      final contenu = BytesBuilder(copy: false);
      await reponse.forEach(contenu.add).timeout(const Duration(seconds: 60));
      if (reponse.statusCode == 200) return contenu.takeBytes();
      debugPrint('Web : ${adresse.host} répond ${reponse.statusCode}');
      // 429 et 5xx : service saturé ; les autres refus sont définitifs.
      if (reponse.statusCode == 429 || reponse.statusCode >= 500) throw const _Sature();
      return null;
    } on _Sature {
      rethrow;
    } on Exception catch (e) {
      debugPrint('Web : ${adresse.host} injoignable ($e)');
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
