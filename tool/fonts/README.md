# TV fonts

Figtree is the app's font under the [SIL Open Font Licence](figtree.txt). The four static weights let a TV choose the same weight as Flutter. Material Icons is from Flutter's MaterialIcons-Regular.otf, copyright Google, under [Apache 2.0](apache-2.0.txt). The subset drops unused glyphs, hints and subroutines.

To repeat the conversion from the repository root with fontTools 4.61.1, set MATERIAL to that file in the Flutter SDK.

```sh
for weight in 400 500 600 700; do
  python3 -m fontTools.varLib.instancer apps/client/assets/fonts/Figtree.ttf --static wght="$weight" -o "tool/fonts/figtree-$weight.ttf"
done
points=$(python3 -c 'import re; print(",".join(re.findall(r"IconData\(0x([a-f0-9]+)", open("apps/client/lib/icons.dart").read())))')
pyftsubset "$MATERIAL" --unicodes="$points" --no-hinting --desubroutinize --output-file=tool/fonts/icons.otf
```

The TV tagline uses a slanted copy of the upright 400 face, retaining its advances.
This matches the client's synthetic italic. The following uses fontTools 4.69.1 only
when remaking the checked-in file. Packaging needs no font tools.

```sh
python3 - <<'PY'
from fontTools.ttLib import TTFont
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.recordingPen import DecomposingRecordingPen

font = TTFont('tool/fonts/figtree-400.ttf', recalcTimestamp=False)
source = font.getGlyphSet()
outlines = {}
for name in font.getGlyphOrder():
    source_pen = DecomposingRecordingPen(source)
    source[name].draw(source_pen)
    pen = TTGlyphPen(None)
    source_pen.replay(TransformPen(pen, (1, 0, 0.213, 1, 0, 0)))
    glyph = outlines[name] = pen.glyph()
    glyph.recalcBounds(font['glyf'])
    font['hmtx'][name] = (font['hmtx'][name][0], glyph.xMin)
font['glyf'].glyphs.update(outlines)
for record in font['name'].names:
    if record.nameID in (1, 3, 4, 6, 16):
        record.string = 'EveryfinSlanted'.encode(record.getEncoding())
font.save('tool/fonts/figtree-slanted.ttf')
PY
```
