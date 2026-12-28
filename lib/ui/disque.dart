import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../modeles.dart';
import 'pochette.dart';

/// La pochette ronde entourée de sillons. Le sillon extérieur est la barre de
/// progression : on le fait glisser du doigt pour avancer ou reculer.
class Disque extends StatefulWidget {
  const Disque({
    super.key,
    required this.morceau,
    required this.position,
    required this.duree,
    required this.onChercher,
    required this.onSuivant,
    required this.onPrecedent,
  });

  final Morceau morceau;
  final Duration position;
  final Duration duree;
  final ValueChanged<Duration> onChercher;
  final VoidCallback onSuivant;
  final VoidCallback onPrecedent;

  @override
  State<Disque> createState() => _DisqueState();
}

class _DisqueState extends State<Disque> {
  /// Progression choisie pendant le glissement.
  double? _doigt;

  double _part(Offset p, double cote) {
    final d = p - Offset(cote / 2, cote / 2);
    // 0 en haut, puis dans le sens des aiguilles d'une montre.
    return (atan2(d.dx, -d.dy) / (2 * pi)) % 1;
  }

  void _lacher() {
    final part = _doigt;
    if (part == null) return;
    widget.onChercher(widget.duree * part);
    setState(() => _doigt = null);
  }

  @override
  Widget build(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;
    final total = widget.duree.inMilliseconds;
    final reel = total == 0 ? 0.0 : (widget.position.inMilliseconds / total).clamp(0.0, 1.0);
    final part = _doigt ?? reel;
    const pas = Duration(seconds: 10);
    Duration borne(Duration d) => d < Duration.zero ? Duration.zero : (d > widget.duree ? widget.duree : d);

    return LayoutBuilder(builder: (context, place) {
      final cote = min(place.maxWidth, place.maxHeight);
      final image = cote * .74;
      return Center(
        child: SizedBox.square(
          dimension: cote,
          child: Stack(alignment: Alignment.center, children: [
            Semantics(
              slider: true,
              label: 'Position dans le morceau',
              value: '${formatDuree(widget.duree * part)} sur ${formatDuree(widget.duree)}',
              increasedValue: formatDuree(borne(widget.position + pas)),
              decreasedValue: formatDuree(borne(widget.position - pas)),
              onIncrease: () => widget.onChercher(borne(widget.position + pas)),
              onDecrease: () => widget.onChercher(borne(widget.position - pas)),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => widget.onChercher(widget.duree * _part(d.localPosition, cote)),
                onPanStart: (d) => setState(() => _doigt = _part(d.localPosition, cote)),
                onPanUpdate: (d) {
                  final p = _part(d.localPosition, cote);
                  // Passer par le haut ne saute pas de la fin au début.
                  if ((p - _doigt!).abs() < .5) setState(() => _doigt = p);
                },
                onPanEnd: (_) => _lacher(),
                onPanCancel: () => setState(() => _doigt = null),
                child: CustomPaint(
                  size: Size.square(cote),
                  painter: _Sillons(part, couleurs.primary, couleurs.surfaceContainerHighest, _doigt != null),
                ),
              ),
            ),
            GestureDetector(
              onHorizontalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (v < -250) widget.onSuivant();
                if (v > 250) widget.onPrecedent();
              },
              child: Pochette(widget.morceau, cote: image, rayon: image / 2),
            ),
            if (_doigt != null)
              DecoratedBox(
                decoration: ShapeDecoration(color: couleurs.surface, shape: const StadiumBorder()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Text(formatDuree(widget.duree * part), style: Theme.of(context).textTheme.titleLarge),
                ),
              ),
          ]),
        ),
      );
    });
  }
}

class _Sillons extends CustomPainter {
  _Sillons(this.part, this.accent, this.piste, this.saisi);

  final double part;
  final Color accent;
  final Color piste;
  final bool saisi;

  @override
  void paint(Canvas toile, Size taille) {
    final centre = taille.center(Offset.zero);
    final cote = taille.width;
    final fin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = piste;
    for (final r in const [.395, .417, .439]) {
      toile.drawCircle(centre, cote * r, fin);
    }
    final rayon = cote * .475;
    final epais = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6;
    toile.drawCircle(centre, rayon, epais..color = piste);
    toile.drawArc(
      Rect.fromCircle(center: centre, radius: rayon),
      -pi / 2,
      2 * pi * part,
      false,
      epais..color = accent,
    );
    final angle = 2 * pi * part - pi / 2;
    toile.drawCircle(
      centre + Offset(cos(angle), sin(angle)) * rayon,
      saisi ? 12 : 8,
      Paint()..color = accent,
    );
  }

  @override
  bool shouldRepaint(_Sillons a) =>
      a.part != part || a.accent != accent || a.piste != piste || a.saisi != saisi;
}
