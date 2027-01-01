part of 'pages.dart';

/// A cue changes only its own line. Moving through a list never rebuilds it.
class _Captions {
  _Captions(web.Element root, PersonPreferences person) : area = add(root, 'captions') {
    top = add(area, 'upper');
    bottom = add(area, 'lower');
    style(person);
  }

  final web.HTMLElement area;

  /// How large the words are. Without it that is up to the person.
  double? share;

  void style(PersonPreferences person) {
    original = person.subtitleColor.value == SubtitleColor.original;
    final background = switch (person.subtitleBackground.value) {
      SubtitleBackground.shaded => 'var(--subtitle-shaded)',
      SubtitleBackground.solid => 'var(--black)',
      SubtitleBackground.none => 'var(--clear)',
    };
    final color = person.subtitleColor.value;
    area.className = 'captions ${person.subtitleEdge.value.name}';
    area.style
      ..fontSize = 'calc(var(--subtitle-fontSize) * var(--growth) * ${share ?? person.subtitleSize.value / 100})'
      ..fontWeight = person.isSubtitleBold.value ? 'var(--subtitle-fontWeight)' : 'var(--body-fontWeight)'
      ..color = color == SubtitleColor.original || color == SubtitleColor.white
          ? 'var(--focus)'
          : 'var(--subtitle-${color.name})';
    top.style.background = background;
    bottom.style.background = background;
    final height = person.subtitleHeight.value;
    bottom.style
      ..bottom = '$height%'
      ..transform = 'translate(-50%, $height%)';
  }

  late bool original;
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
      if (run.style.isBold) span.style.fontWeight = 'var(--title-fontWeight)';
      if (original && run.style.color != null) {
        final rgb = run.style.color!;
        final dark = (rgb >> 16) * 3 + ((rgb >> 8) & 255) * 6 + (rgb & 255) < 900;
        final colour = dark ? ((rgb & 0xfefefe) >> 1) + 0x808080 : rgb;
        span.style.color = '#${colour.toRadixString(16).padLeft(6, '0')}';
      }
    }
  }
}

/// Where the mark of a line is, and how it gets on or where the next press leads.
String _describeAim(LineMark mark, Duration target) {
  final at = formatClock(target);
  return switch ((mark.sign.value, mark.steps)) {
    ((:final direction, :final pace), _) when direction > 0 => '$at  ${'›' * (pace.index + 1)}',
    ((direction: _, :final pace), _) => '${'‹' * (pace.index + 1)}  $at',
    (null, (:final back, :final on)) => '${formatClock(back.place)}  ‹  $at  ›  ${formatClock(on.place)}',
    _ => at,
  };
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
    crop.style.height = '${(size('preview') / pictures.aspectRatio).clamp(1, size('summaryHeight'))}px';
  }

  void show(Duration target, double fraction, Scrubber mark) {
    if (bubble.concealed) bubble.concealed = false;
    final width = widthOf('canvas') - size('gutter') * 2;
    final x = fraction * width;
    final margin = size('preview') / 2 + size('badgeGap');
    bubble.style.transform = 'translateX(-50%) translateX(${x.clamp(margin, width - margin) - x}px)';
    _write(label, _describeAim(mark, target));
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
      image.style.width = '${pictures.columns * size('preview')}px';
      image.onload = ((web.Event _) {
        if (image == _image) crop.concealed = false;
      }).toJS;
      image.src = pictures.sheetUri(session.client, tile.sheet).toString();
    }
    _image!.style.transform =
        'translate(-${tile.column * size('preview')}px, -${tile.row * size('preview') / pictures.aspectRatio}px)';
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

  bool get isShown => _panel != null;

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
