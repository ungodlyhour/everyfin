# TV fonts

Figtree is the app's font under the [SIL Open Font Licence](figtree.txt). The four static weights let a TV choose the same weight as Flutter. Atkinson Hyperlegible Next, for whoever wants letters that are easier to read, is under [the same licence](atkinson.txt). Material Icons is from Flutter's MaterialIcons-Regular.otf, copyright Google, under [Apache 2.0](apache-2.0.txt). The subset drops unused glyphs, hints and subroutines.

To repeat the conversion from the repository root with fontTools 4.61.1, set MATERIAL to that file in the Flutter SDK.

```sh
for weight in 400 500 600 700; do
  python3 -m fontTools.varLib.instancer apps/client/assets/fonts/Figtree.ttf --static wght="$weight" -o "tool/fonts/figtree-$weight.ttf"
  python3 -m fontTools.varLib.instancer apps/client/assets/fonts/AtkinsonHyperlegibleNext.ttf --static wght="$weight" -o "tool/fonts/atkinson-$weight.ttf"
done
points=$(python3 -c 'import re; print(",".join(re.findall(r"IconData\(0x([a-f0-9]+)", open("apps/client/lib/icons.dart").read())))')
pyftsubset "$MATERIAL" --unicodes="$points" --no-hinting --desubroutinize --output-file=tool/fonts/icons.otf
```

Slanted words, such as a tagline or a voice from afar in subtitles, use slanted copies of the upright 400 and 600 faces, retaining their advances.
This matches the client's synthetic italic. The following uses fontTools 4.69.1 only
when remaking the checked-in file. Packaging needs no font tools.

```sh
python3 - <<'PY'
from fontTools.ttLib import TTFont
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.recordingPen import DecomposingRecordingPen

face, weight, output = 'figtree', 400, 'figtree-slanted.ttf'  # and 600, 'figtree-slanted-600.ttf', and both for atkinson
font = TTFont(f'tool/fonts/{face}-{weight}.ttf', recalcTimestamp=False)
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
        record.string = {'figtree': 'EveryfinSlanted', 'atkinson': 'EveryfinReadableSlanted'}[face].encode(record.getEncoding())
font.save('tool/fonts/' + output)
PY
```
