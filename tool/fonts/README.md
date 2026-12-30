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
