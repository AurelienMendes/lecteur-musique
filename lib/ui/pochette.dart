import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../modeles.dart';
import 'services.dart';

/// Pochette d'un morceau. Sans image : des sillons, dans une teinte propre à l'album.
class Pochette extends StatefulWidget {
  const Pochette(this.morceau, {super.key, required this.cote, this.rayon = 6});

  final Morceau? morceau;
  final double cote;
  final double rayon;

  @override
  State<Pochette> createState() => _PochetteState();
}

class _PochetteState extends State<Pochette> {
  Uint8List? _image;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void didUpdateWidget(Pochette ancien) {
    super.didUpdateWidget(ancien);
    if (ancien.morceau?.id != widget.morceau?.id || ancien.morceau?.pochette != widget.morceau?.pochette) {
      _image = null;
      _charger();
    }
  }

  Future<void> _charger() async {
    final m = widget.morceau;
    if (m == null) return;
    final image = await Services.de(context).bibliotheque.image(m, widget.cote > 100 ? 800 : 180);
    if (mounted && widget.morceau?.id == m.id && image != null) setState(() => _image = image);
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.rayon),
      child: SizedBox.square(
        dimension: widget.cote,
        child: image == null
            ? CustomPaint(painter: _SansImage(widget.morceau?.album ?? ''))
            : Image.memory(image, fit: BoxFit.cover, gaplessPlayback: true, excludeFromSemantics: true),
      ),
    );
  }
}

class _SansImage extends CustomPainter {
  _SansImage(this.graine);

  final String graine;

  @override
  void paint(Canvas toile, Size taille) {
    // Teintes de la turquoise au prune, pour rester dans la palette.
    final teinte = 170.0 + graine.codeUnits.fold(0, (a, b) => (a * 31 + b) % 160);
    toile.drawRect(Offset.zero & taille, Paint()..color = HSLColor.fromAHSL(1, teinte, .32, .34).toColor());
    final trait = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = taille.width * .035
      ..color = HSLColor.fromAHSL(1, teinte, .45, .62).toColor();
    final centre = Offset(taille.width * .5, taille.height * .5);
    for (final r in const [.16, .27, .38]) {
      toile.drawCircle(centre, taille.width * r, trait);
    }
  }

  @override
  bool shouldRepaint(_SansImage ancien) => ancien.graine != graine;
}
