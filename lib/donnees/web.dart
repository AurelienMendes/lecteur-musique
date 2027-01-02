import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;

/// Pas de réseau, ou service en panne : à réessayer plus tard.
class HorsLigne implements Exception {
  const HorsLigne();
}

/// Le service demande de réessayer dans un instant.
class Sature extends HorsLigne {
  const Sature([this.attente = const Duration(seconds: 1)]);

  final Duration attente;
}

/// Requêtes vers les bases ouvertes. Elles demandent de dire qui on est.
class Web {
  static const _qui = 'Sillon/0.10 ( https://github.com/AurelienMendes/lecteur-musique )';

  final _client = HttpClient()
    ..userAgent = _qui
    ..connectionTimeout = const Duration(seconds: 15);

  /// Contenu de la page, ou null si elle n'existe pas. Un service saturé est réessayé
  /// quelques fois ; avec [insister] à false, l'appelant s'en charge ([Sature]).
  Future<Uint8List?> octets(Uri adresse, {bool insister = true}) async {
    for (final pause in [if (insister) ...const [2, 5, 12]]) {
      try {
        return await _essayer(adresse);
      } on Sature {
        await Future<void>.delayed(Duration(seconds: pause));
      }
    }
    return _essayer(adresse);
  }

  Future<Uint8List?> _essayer(Uri adresse) async {
    try {
      final requete = await _client.getUrl(adresse);
      final reponse = await requete.close().timeout(const Duration(seconds: 30));
      final contenu = BytesBuilder(copy: false);
      await reponse.forEach(contenu.add).timeout(const Duration(seconds: 60));
      if (reponse.statusCode == 200) return contenu.takeBytes();
      // 429 et 5xx : service saturé ; les autres refus sont définitifs.
      if (reponse.statusCode == 429 || reponse.statusCode >= 500) {
        final secondes = int.tryParse(reponse.headers.value('retry-after') ?? '') ?? 1;
        throw Sature(Duration(seconds: secondes.clamp(1, 60)));
      }
      debugPrint('Web : ${adresse.host} répond ${reponse.statusCode}');
      return null;
    } on Sature {
      rethrow;
    } on Exception catch (e) {
      debugPrint('Web : ${adresse.host} injoignable ($e)');
      throw const HorsLigne();
    }
  }

  Future<Object?> json(Uri adresse, {bool insister = true}) async {
    final o = await octets(adresse, insister: insister);
    if (o == null) return null;
    try {
      return jsonDecode(utf8.decode(o));
    } on FormatException {
      throw const HorsLigne();
    }
  }
}
