part of 'pages.dart';

/// A cue changes only its own line. Moving through a list never rebuilds it.
class _Captions {
  _Captions(web.Element root, PersonPreferences person)
    : original = person.subtitleColor.value == SubtitleColor.original {
    final area = add(root, 'captions');
    final edge = switch (person.subtitleEdge.value) {
      SubtitleEdge.shadow => '0 3px 5px black, 0 0 4px black',
      SubtitleEdge.outline => '-2px 0 black, 0 2px black, 2px 0 black, 0 -2px black',
      SubtitleEdge.raised => '-2px -2px #ccc, 2px 2px black',
      SubtitleEdge.depressed => '2px 2px #ccc, -2px -2px black',
      SubtitleEdge.none => 'none',
    };
    final background = switch (person.subtitleBackground.value) {
      SubtitleBackground.shaded => 'rgba(0,0,0,.65)',
      SubtitleBackground.solid => 'black',
      SubtitleBackground.none => 'transparent',
    };
    area.style
      ..fontSize = '${person.subtitleSize.value * .54}px'
      ..fontWeight = person.isSubtitleBold.value ? '600' : '400'
      ..textShadow = edge
      ..color = switch (person.subtitleColor.value) {
        SubtitleColor.original || SubtitleColor.white => 'white',
        SubtitleColor.grey => '#bfc4cc',
        SubtitleColor.yellow => '#ffe45c',
        SubtitleColor.green => '#7cf08a',
        SubtitleColor.cyan => '#7ce8f5',
      };
    top = add(area, 'upper')..style.background = background;
    bottom = add(area, 'lower')..style.background = background;
    bottom.style.bottom = '${person.subtitleHeight.value}%';
  }

  final bool original;
  late final web.HTMLElement top, bottom;

  void show(SubtitleText text) {
    _line(top, text.top);
    _line(bottom, text.main);
  }

  void _line(web.HTMLElement line, SubtitleWords words) {
    line.textContent = '';
    for (final run in words.runs) {
      final span = add(line, '', run.text, 'span');
      if (run.style.isItalic) span.style.fontStyle = 'italic';
      if (run.style.isBold) span.style.fontWeight = '700';
      if (original && run.style.color != null) {
        final rgb = run.style.color!;
        final dark = (rgb >> 16) * 3 + ((rgb >> 8) & 255) * 6 + (rgb & 255) < 900;
        final colour = dark ? ((rgb & 0xfefefe) >> 1) + 0x808080 : rgb;
        span.style.color = '#${colour.toRadixString(16).padLeft(6, '0')}';
      }
    }
  }
}

class _Preview {
  _Preview(web.Element marker, this.session) {
    bubble = add(marker, 'bubble')..concealed = true;
    crop = add(bubble, 'tile')..concealed = true;
    label = add(bubble, 'aim');
  }

  final Session session;
  late final web.HTMLElement bubble, crop, label;
  SeekPreviews? _pictures;
  SeekPreview? _last;
  web.HTMLImageElement? _image;
  int? _sheet;

  void update(BaseItemDto? item, MediaSourceInfo? source) {
    if (item == null || source?.id == null) {
      if (_pictures != null) clear();
      _pictures = null;
      return;
    }
    final pictures = SeekPreviews.of(item, source!, maxWidth: 320);
    if (pictures == _pictures) return;
    clear();
    _pictures = null;
    if (pictures == null) return;
    // Keep a single decoded sheet, at most 12 MiB at four bytes a pixel.
    final sizes = item.trickplay![source.id] as Map<String, Object?>;
    final rows = sizes.values
        .whereType<Map<String, Object?>>()
        .map(TrickplayInfoDto.new)
        .firstWhere(
          (size) =>
              size.width == pictures.width && size.height == pictures.height && size.tileWidth == pictures.columns,
        )
        .tileHeight;
    if (rows == null || pictures.width * pictures.height * pictures.columns * rows > 3 * 1024 * 1024) return;
    _pictures = pictures;
    crop.style.height = '${(320 / pictures.aspectRatio).clamp(1, 250)}px';
  }

  void show(Duration target, double fraction, Scrubber mark) {
    if (bubble.concealed) bubble.concealed = false;
    final x = fraction * 1752;
    bubble.style.left = '${x.clamp(210, 1542) - x}px';
    final at = timeOf(target);
    final sign = mark.sign.value;
    final steps = mark.steps;
    _write(
      label,
      sign != null
          ? sign.direction > 0
                ? '$at  ${'›' * (sign.pace.index + 1)}'
                : '${'‹' * (sign.pace.index + 1)}  $at'
          : steps == null
          ? at
          : '${timeOf(steps.back.place)}  ‹  $at  ›  ${timeOf(steps.on.place)}',
    );
    final pictures = _pictures;
    if (pictures == null) return;
    final tile = pictures.at(target);
    if (tile == _last) return;
    _last = tile;
    if (tile.sheet != _sheet) {
      _sheet = tile.sheet;
      _image?.removeAttribute('src');
      crop.concealed = true;
      crop.textContent = '';
      final image = _image = add(crop, '', null, 'img') as web.HTMLImageElement;
      image.decoding = 'async';
      image.style.width = '${pictures.columns * 320}px';
      image.onload = ((web.Event _) {
        if (image == _image) crop.concealed = false;
      }).toJS;
      image.src = pictures.sheetUri(session.client, tile.sheet).toString();
    }
    _image!.style.transform = 'translate(-${tile.column * 320}px, -${tile.row * 320 / pictures.aspectRatio}px)';
  }

  void hide() {
    if (!bubble.concealed) bubble.concealed = true;
  }

  void clear() {
    hide();
    crop.concealed = true;
    _image?.removeAttribute('src');
    crop.textContent = '';
    _image = null;
    _last = null;
    _sheet = null;
  }
}

class _Information {
  _Information(this.root, this.session);
  final web.Element root;
  final Session session;
  Playback get playback => session.playback;
  late final extras = VideoExtras(client: session.client, logger: session.platform.log);
  web.HTMLElement? _panel;
  Timer? _timer;
  bool _asking = false;
  PlayedSound? _sound;

  void update() {
    if (!session.preferences.isInfoShown.value || !playback.isOpen) return hide();
    if (_timer != null) return;
    _panel = add(root, 'watch-info');
    _timer = Timer.periodic(liveStatsRefresh, (timer) => _look(timer.tick % 5 == 0));
    unawaited(_look(true));
  }

  Future<void> _look(bool ask) async {
    final panel = _panel;
    if (panel == null) return;
    final stats = playback.liveStats;
    final state = playback.state.value;
    final direct = state.method == PlayMethod.directPlay;
    if (ask && !_asking) {
      _asking = true;
      final view = stats.view;
      final sound = await playback.getPlayedSound();
      final conversion = direct ? null : await extras.getConversion();
      _asking = false;
      if (_panel != panel || view != stats.view) return;
      _sound = sound;
      stats.hear(conversion, asked: view);
    }
    await stats.measure(made: stats.conversion.made);
    if (panel != _panel) return;
    final video = state.source?.videoStream;
    final samples = stats.samples.value;
    final latest = samples.lastOrNull;
    String graph(double? Function(LiveSample) value) {
      final values = samples.map(value).toList();
      final peak = values.nonNulls.fold(0.01, (p, n) => n > p ? n : p);
      return values.map((n) => n == null ? ' ' : '▁▂▃▄▅▆▇█'[(7 * n / peak).round().clamp(0, 7)]).join();
    }

    String rate(int bits) => '${(bits / 1000000).toStringAsFixed(1)} Mbps';
    _write(
      panel,
      [
        t('playback_info'),
        direct ? t('info_original') : t('info_sent_as') + '  HLS',
        if (video != null)
          [
            video.codec?.toUpperCase(),
            if (video.width != null) '${video.width} × ${video.height}',
          ].nonNulls.join('   '),
        if (state.source?.bitrate case final rateOfFile?) "${t('info_bitrate')}   ${rate(rateOfFile)}",
        if (_sound case final sound?)
          [
            t('info_heard'),
            sound.codec?.toUpperCase(),
            if (sound.channels != null) t('info_channel_count', {'count': '${sound.channels}'}),
            if (sound.sampleRate case final hz?) '${hz / 1000} kHz',
          ].nonNulls.join('   '),
        if (!direct && stats.conversion.percent != null)
          "${t('info_done')}   ${stats.conversion.percent!.toStringAsFixed(1)}%",
        if (latest?.averageIncoming case final incoming?) ...[
          "${t('info_incoming')}   ${rate(incoming)}",
          graph((s) => s.averageIncoming?.toDouble()),
        ],
        if (latest?.buffered case final buffered?) ...[
          "${t('info_buffer')}   ${(buffered.inMilliseconds / 1000).toStringAsFixed(1)} s",
          graph((s) => s.buffered?.inMilliseconds.toDouble()),
        ],
      ].join('\n'),
    );
  }

  void hide() {
    _timer?.cancel();
    _timer = null;
    _panel?.remove();
    _panel = null;
    _sound = null;
  }
}
