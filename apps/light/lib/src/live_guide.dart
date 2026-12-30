part of 'pages.dart';

// Chromium 69 can leave thousands of replaced text nodes awaiting collection.
void _writeLabel(web.Element element, String text) {
  final label = element.firstChild;
  if (label == null) {
    element.textContent = text;
  } else if (label.nodeValue != text) {
    label.nodeValue = text;
  }
}

class _Listing {
  _Listing(this.live, this.guideMode) {
    root = add(page.root, guideMode ? 'live-list guide' : 'live-list channels');
    final bar = add(root, 'bar');
    tabs = [
      add(bar, 'button guide-tab', t('guide')),
      add(bar, 'button channels-tab', t('channels')),
      if (guideMode) add(bar, 'button now-tab', t('now')),
      add(bar, 'button number-tab', t('channel_number')),
    ];
    tab = guideMode ? 0 : 1;
    tabs[tab].classList.add('current');
    add(tabs.last, 'glyph numberKeys');
    title = add(root, 'live-title type-heading');
    hours = add(root, 'facts live-hours type-small');
    summary = add(root, 'live-summary type-small');
    final scale = add(root, 'live-scale');
    day = add(scale, 'live-day');
    if (guideMode) {
      for (var offset = Duration.zero; offset < span; offset += guideStep) {
        times.add(add(scale, 'live-time'));
      }
    } else {
      add(scale, 'live-time', t('on_now'));
    }
    track = add(add(root, 'live-viewport'), 'live-track');
    marker = add(root, 'live-now');
  }

  static final span = guideStep * 6;
  final _LivePage live;
  int get step => size(guideMode ? 'guideRow' : 'channelRow');
  int get left => size('station') - size('gap');
  Timer? change;
  final bool guideMode;
  GuideCursor get cursor => live.cursor;
  Guide get guide => live.guide;
  Page get page => live.page;
  late final web.HTMLElement root, title, hours, summary, day, track, marker;
  String? described;
  Timer? describe;
  final times = <web.HTMLElement>[];
  late final List<web.HTMLElement> tabs;
  late int tab;
  bool bar = false;
  final rows = Window<_LiveRow>();
  LiveWindow? window;
  Timer? rest;
  web.HTMLElement? panel;
  Action? answer;
  int search = 0;

  void remove() {
    change?.cancel();
    describe?.cancel();
    described = null;
    rest?.cancel();
    rows.clear((row) => row.remove());
    root.remove();
  }

  void goTo(BaseItemDto channel) {
    final request = ++search;
    closePanel();
    bar = false;
    final row = guide.knownIndexOf(channel.id!);
    if (row != null) {
      cursor.goToRow(row);
    } else {
      guide.indexOf(channel.id!).then((row) {
        if (live.listing != this || search != request || row == null) return;
        cursor.goToRow(row);
        draw();
      });
    }
    draw();
  }

  void now() {
    closePanel();
    bar = false;
    cursor.goToNow();
    draw();
  }

  void press(Key key) {
    search++;
    change?.cancel();
    if (panel != null) {
      if (key == Key.back) return live.fromCard ? page.back() : closePanel();
      if (key == Key.ok) answer?.call();
      return;
    }
    if (key == Key.back) {
      if (guideMode && cursor.place.value.time != null) return now();
      if (live.strip != null) return live.dismiss();
      if (guideMode) return live.browse(guideMode: false);
      return page.back();
    }
    if (bar) {
      switch (key) {
        case Key.left:
          tab = (tab - 1).clamp(0, tabs.length - 1);
        case Key.right:
          tab = (tab + 1).clamp(0, tabs.length - 1);
        case Key.up:
          return page.upToMusic();
        case Key.down:
          if (tab < 2 && (tab == 0) != guideMode) return live.browse(guideMode: !guideMode);
          bar = false;
        case Key.ok:
          if (tab == tabs.length - 1) return live.dial.pad();
          if (tab == 2) return now();
          if ((tab == 0) != guideMode) return live.browse(guideMode: !guideMode);
          bar = false;
        default:
          return;
      }
      if (bar && tab < 2 && (tab == 0) != guideMode) {
        change = Timer(delay('backdropDelay'), () => live.browse(guideMode: !guideMode, bar: true));
      }
    } else {
      switch (key) {
        case Key.up:
          if (!cursor.moveBy(-1)) bar = true;
        case Key.down:
          cursor.moveBy(1);
        case Key.left:
          if (!guideMode || cursor.place.value.isOnChannel) {
            bar = true;
          } else {
            cursor.left();
          }
        case Key.right:
          if (!guideMode) return live.browse(guideMode: true);
          cursor.right();
        case Key.ok:
          final channel = guide.channels.value[cursor.place.value.row];
          if (channel == null) {
            unawaited(guide.channels.value.retry(cursor.place.value.row));
            return;
          }
          if (guideMode && !cursor.place.value.isOnChannel) {
            final cell = cursor.cell;
            if (cell?.programme case final programme? when !programme.isOnAt(live.now))
              return details(channel, programme);
            if (cell?.isLoaded == false && cursor.place.value.time != null) return;
          }
          return live.tune(channel);
        default:
          return;
      }
    }
    draw();
  }

  void details(BaseItemDto channel, Programme show) {
    final box = panel = add(root, 'live-panel');
    add(box, 'eyebrow', _channelName(channel));
    add(box, 'live-title', show.name);
    add(box, 'facts', '${describeDay(show.start.toLocal(), today: live.now.toLocal())}   ${liveHours(show)}');
    final about = add(box, 'overview', show.episodeTitle);
    live.session.liveTv.getProgramme(show.id).then((item) {
      if (panel == box && item.overview != null) about.textContent = plainText(item.overview!);
    }).ignore();
    final watch = show.isOnAt(live.now);
    page.select(add(box, 'button', watch ? t('watch') : t('back')));
    answer = () {
      if (!watch && live.fromCard) return page.back();
      closePanel();
      if (watch && show.isOnAt(live.now)) live.tune(channel);
    };
  }

  void closePanel() {
    if (panel == null) return;
    panel?.remove();
    panel = null;
    answer = null;
    draw();
  }

  void draw({bool refresh = false}) {
    final list = guide.channels.value;
    final place = cursor.place.value;
    final now = live.now;
    final view = LiveWindow(
      cursor.top.toInt(),
      list.total ?? 0,
      guideMode ? place.start : cursor.earliest,
      width: widthOf('canvas') - size('gutter') - left,
      span: span,
    );
    final scrolled = view.top != window?.top;
    final shifted = view.start != window?.start;
    window = view;
    if (shifted) {
      _writeLabel(day, describeDay(view.start.toLocal(), today: now.toLocal()));
      for (final (index, label) in times.indexed) {
        _writeLabel(label, liveTime(view.start.add(guideStep * index)));
      }
    }
    if (guideMode && (refresh || shifted)) {
      marker.concealed = now.isBefore(view.start) || !now.isBefore(view.end);
      marker.style.transform = 'translateX(${size('gutter') + left + view.x(now)}px)';
    }
    if (scrolled) {
      track.style.transform = 'translateY(-${view.top * step}px)';
      // Move the row that just went out of sight to the other end.
      final spare = <_LiveRow>[];
      rows.show(view.kept, (i) => (spare.isEmpty ? _LiveRow(track) : spare.removeLast())..move(i, step), spare.add);
      for (final row in spare) {
        row.remove();
      }
    }
    if (scrolled || shifted || refresh) {
      for (final row in rows.values) {
        if (refresh || shifted || row.channel == null) row.draw(this, view, now);
      }
    }
    final row = rows[place.row];
    final time = guideMode ? place.time ?? now : now;
    final show = row.at(time)?.programme;
    final channel = list[place.row];
    _writeLabel(title, show?.name ?? (channel == null ? '…' : _channelName(channel)));
    _writeLabel(
      hours,
      show == null
          ? ''
          : [
              liveHours(show),
              ?channel?.name,
              ?show.episodeTitle,
              formatRuntime(show.end.difference(show.start)),
            ].join('   ·   '),
    );
    if (guideMode && show?.id != described) {
      describe?.cancel();
      described = show?.id;
      summary.textContent = '';
      if (show != null) {
        describe = Timer(delay('restDelay'), () {
          live.session.liveTv.getProgramme(show.id).then((item) {
            if (described == show.id) summary.textContent = plainText(item.overview ?? '');
          }).ignore();
        });
      }
    }
    if (panel == null && !live.dial.open) {
      page.select(
        bar
            ? tabs[tab]
            : !guideMode
            ? row.root
            : row.focus(time, onChannel: place.isOnChannel),
      );
    }
    if (scrolled || shifted || refresh) {
      for (final i in view.ahead) {
        if (list[i] == null) unawaited(list.ensure(i));
      }
      if (!guide.isBusy) {
        final ids = [for (final i in view.ahead) ?list[i]?.id];
        unawaited(
          guideMode ? guide.load(ids, from: view.start, to: view.end.add(guideStep)) : guide.loadNext(ids, now),
        );
      }
      if (scrolled && !refresh) {
        rest?.cancel();
        rest = Timer(delay('focusDuration'), pictures);
      } else if (rest?.isActive != true) {
        pictures();
      }
    }
  }

  void pictures() {
    for (final row in rows.values) {
      row.logo(live.session);
    }
  }
}

class _LiveRow {
  _LiveRow(web.Element parent) : root = add(parent, 'live-row') {
    station = add(root, 'station');
    image = add(add(station, 'station-icon'), 'art', null, 'img') as web.HTMLImageElement;
    image.alt = '';
    number = add(station, 'station-number');
    name = add(station, 'station-name');
  }

  late int index;
  final web.HTMLElement root;
  late final web.HTMLElement station, number, name;
  late final web.HTMLImageElement image;
  BaseItemDto? channel;
  List<GuideCell> cells = const [];
  final boxes = Window<web.HTMLElement>();
  DateTime? start;
  int? revision;

  void move(int to, int step) {
    index = to;
    root.style.top = '${index * step}px';
    channel = null;
  }

  void draw(_Listing list, LiveWindow view, DateTime now) {
    final item = list.guide.channels.value[index];
    if (channel == null || channel != item) {
      channel = item;
      start = null;
      image.removeAttribute('src');
      _writeLabel(name, item?.name ?? '…');
      _writeLabel(number, item?.channelNumber ?? '');
    }
    if (item == null) {
      cells = const [];
      boxes.clear((box) => box.remove());
      return;
    }
    final guide = list.guide;
    final id = item.id!;
    if (!list.guideMode) {
      final showing = guide.lookAt(id, now);
      final cell = showing.now;
      cells = [cell];
      boxes.show([0], (_) => add(root, 'live-current'), (e) => e.remove());
      final current = boxes[0];
      current.textContent = _label(cell);
      if (cell.programme case final programme?) {
        add(current, 'facts type-detail', t('until_time', {'time': liveTime(programme.end)}));
        if (showing.next case final next?) add(current, 'coming type-small', '${liveTime(next.start)}    ${next.name}');
        add(add(current, 'progress'), 'done').style.width = '${100 * programme.progressAt(now)}%';
      }
      return;
    }
    if (start == view.start && revision == guide.revision.value) return;
    revision = guide.revision.value;
    final latest = guide.cells(id, from: view.start, to: view.end);
    // Another channel's programmes arrived. Leave this row alone.
    if (start == view.start && cells.length == latest.length && latest.indexed.every((e) => cells[e.$1] == e.$2)) {
      return;
    }
    start = view.start;
    cells = latest;
    final shown = view.visible(cells).toList();
    final spare = <web.HTMLElement>[];
    boxes.show(
      shown.map((part) => part.cell.start.millisecondsSinceEpoch),
      (_) => spare.isEmpty ? add(root, 'live-cell') : spare.removeLast(),
      (box) => box == list.page.focus ? box.remove() : spare.add(box),
    );
    for (final box in spare) {
      box.remove();
    }
    for (final (:cell, :left, :width) in shown) {
      final box = boxes[cell.start.millisecondsSinceEpoch];
      box.style.left = '${list.left + left}px';
      box.style.width = '${width}px';
      _writeLabel(box, _label(cell));
      final programme = cell.programme;
      final detail = [
        if (programme?.isLive == true) t('live'),
        ?programme?.episodeCode,
        ?programme?.episodeTitle,
      ].join(' · ');
      box.setAttribute('data-detail', detail);
    }
  }

  String _label(GuideCell cell) => cell.programme?.name ?? (cell.isLoaded ? t('no_guide') : '…');
  GuideCell? at(DateTime time) => cells.where((cell) => cell.contains(time)).firstOrNull;

  web.HTMLElement focus(DateTime time, {required bool onChannel}) {
    if (onChannel) return station;
    final cell = at(time);
    return cell == null ? station : boxes[cell.start.millisecondsSinceEpoch];
  }

  void logo(Session session) {
    if (image.hasAttribute('src')) return;
    if (channel?.channelLogo case final art?) {
      image.src = art
          .uriWithin(session.client, width: pixels(size('channelLogo')), height: pixels(size('logoLine')))
          .toString();
    }
  }

  void remove() {
    image.removeAttribute('src');
    root.remove();
  }
}
