import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Whether a browser makes ordinary colours of HDR for a screen that has no others. None says so, and those that do not show
/// such a film grey and faint. So this has it show one picture in HDR, out of sight, and looks at what comes out.
Future<bool> convertsHdr() async {
  final address = web.URL.createObjectURL(
    web.Blob([base64Decode(_white).toJS].toJS, web.BlobPropertyBag(type: 'video/mp4')),
  );
  final video = web.HTMLVideoElement()
    ..muted = true
    ..preload = 'auto'
    ..src = address
    ..style.cssText = 'position:fixed;width:1px;height:1px;opacity:0';
  final canvas = web.HTMLCanvasElement()
    ..width = 1
    ..height = 1;
  final paper = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
  web.document.body!.append(video);
  try {
    for (final watch = Stopwatch()..start(); watch.elapsed < _patience;) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      paper.drawImage(video, 0, 0, 1, 1);
      final [_, green, _, isThere] = paper.getImageData(0, 0, 1, 1).data.toDart;
      if (isThere != 0) {
        return green > _brightest;
      }
    }
    return false;
  } on Object {
    return false;
  } finally {
    video
      ..remove()
      ..removeAttribute('src')
      ..load();
    web.URL.revokeObjectURL(address);
  }
}

const _patience = Duration(seconds: 1);

/// White paper is 145 of 255 in the file, and this much brighter for whoever knows what that means in HDR.
const _brightest = 165;

/// An MP4 with one picture in H.264, which every browser knows: all of it as bright as white paper (203 nits), in PQ. Made with
/// `ffmpeg -f lavfi -i "color=black:size=64x64:rate=25:duration=0.04,format=yuv420p,geq=lum=143:cb=128:cr=128,`
/// `setparams=color_primaries=bt2020:color_trc=smpte2084:colorspace=bt2020nc:range=tv" -c:v libx264 -preset veryslow`
/// `-x264-params colorprim=bt2020:transfer=smpte2084:colormatrix=bt2020nc -movflags +faststart -bsf:v filter_units=remove_types=6`
const _white =
    'AAAAIGZ0eXBpc29tAAACAGlzb21pc28yYXZjMW1wNDEAAAMIbW9vdgAAAGxtdmhkAAAAAAAAAAAAAAAAAAAD6AAAACgAAQAAAQAAAAAAAAAAAAAAAAEA'
    'AAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAld0cmFrAAAAXHRraGQAAAADAAAAAAAA'
    'AAAAAAABAAAAAAAAACgAAAAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAAEAAAABAAAAAAAAkZWR0cwAAABxl'
    'bHN0AAAAAAAAAAEAAAAoAAAAAAABAAAAAAHPbWRpYQAAACBtZGhkAAAAAAAAAAAAAAAAAAAyAAAAAgBVxAAAAAAALWhkbHIAAAAAAAAAAHZpZGUAAAAA'
    'AAAAAAAAAABWaWRlb0hhbmRsZXIAAAABem1pbmYAAAAUdm1oZAAAAAEAAAAAAAAAAAAAACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAA'
    'ATpzdGJsAAAA1nN0c2QAAAAAAAAAAQAAAMZhdmMxAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAEAAQABIAAAASAAAAAAAAAABDExhdmMgbGlieDI2NAAA'
    'AAAAAAAAAAAAAAAAAAAAAAAAGP//AAAAOWF2Y0MBZAAK/+EAHGdkAAqscgREJsBahIgEoAAAAwAgAAAGQeJEsIwBAAZo6EOPLIv9+PgAAAAAE2NvbHJu'
    'Y2x4AAkAEAAJAAAAABBwYXNwAAAAAQAAAAEAAAAUYnRydAAAAAAAABtYAAAAAAAAABhzdHRzAAAAAAAAAAEAAAABAAACAAAAABxzdHNjAAAAAAAAAAEA'
    'AAABAAAAAQAAAAEAAAAUc3RzegAAAAAAAAAjAAAAAQAAABRzdGNvAAAAAAAAAAEAAAM4AAAAPXVkdGEAAAA1bWV0YQAAAAAAAAAhaGRscgAAAAAAAAAA'
    'bWRpcmFwcGwAAAAAAAAAAAAAAAAIaWxzdAAAAAhmcmVlAAAAK21kYXQAAAAfZYiBAAV//vZzfApJWOVLgV29pY3LTzvWaB8A/xlAQQ==';
