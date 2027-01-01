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

enum _Tool { day, now, filter, number, settings }

class _Listing {
  _Listing(this.live, this.guideMode, {required this.narrow, required this.bar}) {
    root = add(
      page.root,
      narrow
          ? 'live-list channels channel-list'
          : guideMode
          ? 'live-list guide'
          : 'live-list channels',
    );
    if (narrow) {
      add(root, 'type-title', t('channels'));
    } else {
      final line = add(root, 'sub-bar');
      tabs = [for (final section in sections) add(line, 'button ${section.name}-tab', section.label)];
      tab = sections.indexOf(guideMode ? LiveTvTab.guide : LiveTvTab.channels);
      tabs[tab].classList.add('current');
      final head = add(root, 'guide-head');
      if (guideMode) {
        final band = add(head, 'guide-band');
        title = add(band, 'live-title type-guideTitle');
        hours = add(band, 'live-hours type-small');
        summary = add(band, 'live-summary type-guideSummary');
      }
      final actions = add(head, 'live-tools');
      void tool(_Tool id, String icon, String label, {bool symbol = false}) {
        final button = tools[id] = add(actions, symbol ? 'button symbol' : 'button')..title = label;
        add(button, 'glyph $icon');
        if (!symbol) add(button, 'tool-label', label);
      }

      if (guideMode) {
        tool(_Tool.day, 'date', t('day'));
        tool(_Tool.now, 'now', t('now'));
      }
      tool(_Tool.filter, 'filter', describeChannelFilter(guide.filter.value));
      tool(_Tool.number, 'number', t('channel_number'), symbol: guideMode);
      if (guideMode) tool(_Tool.settings, 'settings', t('guide_settings'), symbol: true);
      selectedTool = tools.keys.first;
    }
    if (guideMode) {
      scale = add(root, 'live-scale');
      day = add(scale, 'live-day');
      for (var offset = Duration.zero; offset < live.span; offset += guideStep) {
        times.add(add(scale, 'live-time'));
      }
      marker = add(root, 'live-now');
    }
    track = add(add(root, 'live-viewport'), 'live-track');
  }

  final _LivePage live;
  final bool guideMode, narrow;
  int get step => size(guideMode ? 'guideRow' : 'channelRow');
  GuideCursor get cursor => live.cursor;
  Guide get guide => live.guide;
  GuideSettings get settings => live.session.liveTv.settings;
  Page get page => live.page;
  Timer? change, describe, rest;
  late final web.HTMLElement root, title, hours, summary, scale, day, track, marker;
  String? described;
  final times = <web.HTMLElement>[];
  late final sections = live.strip == null && live.sections != null
      ? live.sections!.tabs
      : [LiveTvTab.guide, LiveTvTab.channels];
  late final List<web.HTMLElement> tabs;
  late int tab;
  bool bar;
  bool inTools = false;

  /// Whether the remote is on a channel or a programme, and not on what is above them.
  bool get isOnRows => !bar && !inTools;
  final tools = <_Tool, web.HTMLElement>{};
  late _Tool selectedTool;
  final rows = Window<_LiveRow>();
  _LiveRow? highlighted;
  LiveWindow? window;
  GuidePlace? drawn;
  web.HTMLElement? empty;
  int search = 0;
  int look = 0;
  final summaries = <String, String>{};

  void append(LiveTvTab section) {
    if (live.strip != null) return;
    tabs.add(add(tabs.first.parentElement!, 'button ${section.name}-tab', section.label));
  }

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
    bar = inTools = false;
    final row = guide.knownIndexOf(channel.id!);
    if (row != null) {
      cursor.goToRow(row);
    } else {
      cursor.goToChannel(channel.id!).then((found) {
        if (live.listing != this || search != request) return;
        if (!found && guide.filter.value != ChannelFilter.all) {
          guide.filter.value = ChannelFilter.all;
          goTo(channel);
        } else {
          draw();
        }
      });
    }
    draw();
  }

  void now() {
    bar = inTools = false;
    cursor.goToNow();
    draw();
  }

  void _useTool() {
    switch (selectedTool) {
      case _Tool.day:
        final today = live.now.toLocal();
        final shown = cursor.place.value.start.toLocal();
        live.options.show(t('day'), [
          for (final date in cursor.days)
            (
              name: describeDay(date, today: today),
              on: date == dayOf(shown),
              choose: () {
                cursor.goTo(cursor.onDay(date));
                inTools = false;
                draw();
              },
            ),
        ]);
      case _Tool.now:
        now();
      case _Tool.filter:
        live.options.show(t('channels'), [
          for (final filter in channelFilters)
            (
              name: describeChannelFilter(filter),
              on: guide.filter.value == filter,
              choose: () {
                inTools = false;
                guide.filter.value = filter;
                draw(refresh: true);
              },
            ),
        ]);
      case _Tool.number:
        live.dial.pad();
      case _Tool.settings:
        live.guideSettings();
    }
  }

  void hold() {
    final channel = guide.channels.value[cursor.place.value.row];
    if (channel == null) return;
    final show = guideMode && !cursor.place.value.isOnChannel ? cursor.cell?.programme : null;
    final options = live.options;
    final isOn = show?.isOnAt(live.now) ?? true;
    options.show(show?.name ?? channel.name ?? '', [
      if (isOn) (name: t('watch'), on: false, choose: () => live.tune(channel)),
      if (show == null)
        (
          name: channel.isFavorite ? t('favorite_remove') : t('favorite_add'),
          on: false,
          choose: () => options.favorite(channel, !channel.isFavorite),
        )
      else ...[
        ...options.recordings(show),
        (name: t('open_details'), on: false, choose: () => details(show)),
      ],
      if (show == null && live.session.care.canPut(channel))
        (
          name: t('care_more'),
          on: false,
          choose: () => unawaited(page.app.openCare(live.session, live.returnToList, title: channel)),
        ),
    ]);
  }

  void press(Key key) {
    search++;
    change?.cancel();
    if (key == Key.back) {
      return live.strip == null ? page.back() : live.dismiss();
    }
    if (bar) {
      switch (key) {
        case Key.left || Key.right:
          tab = (tab + (key == Key.right ? 1 : -1)).clamp(0, tabs.length - 1);
          final here = guideMode ? LiveTvTab.guide : LiveTvTab.channels;
          if (sections[tab] != here) change = Timer(delay('backdropDelay'), () => _openTab(true));
        case Key.up:
          return page.upToMusic();
        case Key.down || Key.ok:
          return _openTab(false, tools: key == Key.down);
        default:
          return;
      }
    } else if (inTools) {
      switch (key) {
        case Key.up:
          inTools = false;
          if (live.strip == null) bar = true;
        case Key.down:
          inTools = false;
        case Key.ok:
          return _useTool();
        case Key.left || Key.right:
          final visible = tools.keys.where((id) => !tools[id]!.concealed).toList();
          selectedTool =
              visible[(visible.indexOf(selectedTool) + (key == Key.right ? 1 : -1)).clamp(0, visible.length - 1)];
        default:
          return;
      }
    } else {
      switch (key) {
        case Key.up:
          if (!cursor.moveBy(-1) && !narrow) inTools = true;
        case Key.down:
          cursor.moveBy(1);
        case Key.left:
          if (narrow) return live.dismiss();
          if (guideMode) cursor.left();
        case Key.right:
          if (narrow) return;
          if (!guideMode) return live.browse(guideMode: true);
          cursor.right();
        case Key.ok:
          if (empty != null) {
            final channels = guide.channels.value;
            if (channels.failure != null || guide.filter.value == ChannelFilter.all) {
              return unawaited(channels.retry(0));
            }
            guide.filter.value = ChannelFilter.all;
            return;
          }
          final channel = guide.channels.value[cursor.place.value.row];
          if (channel == null) {
            unawaited(guide.channels.value.retry(cursor.place.value.row));
            return;
          }
          if (guideMode && !cursor.place.value.isOnChannel) {
            final cell = cursor.cell;
            if (cell?.programme case final programme? when !programme.isOnAt(live.now)) {
              return details(programme);
            }
            if (cell?.isLoaded == false && cursor.place.value.time != null) return;
          }
          return live.tune(channel);
        default:
          return;
      }
    }
    draw();
  }

  void _openTab(bool preview, {bool tools = false}) {
    final section = sections[tab];
    if (section == LiveTvTab.guide || section == LiveTvTab.channels) {
      if ((section == LiveTvTab.guide) != guideMode) {
        live.browse(guideMode: !guideMode, bar: preview);
        if (tools) live.listing!.showTools();
        return;
      }
      bar = preview;
      inTools = tools;
      draw();
    } else {
      live.sections!.show(section, preview);
    }
  }

  void showTools() {
    inTools = true;
    draw();
  }

  void details(Programme show) {
    page.app.programme(live.session, show.id, live.returnToList, guide: page);
  }

  void _band(Programme? show, BaseItemDto? channel) {
    _writeLabel(title, show?.name ?? channel?.name ?? '');
    final badge = show == null ? null : badgeOf(show, settings);
    final plan = show == null ? null : describePlan(show, now: live.now);
    final facts = guideFacts(show, channel);
    if (hours.lastElementChild?.textContent != facts || hours.getAttribute('data-badge') != '$plan/$badge') {
      hours.textContent = '';
      hours.setAttribute('data-badge', '$plan/$badge');
      if (plan != null) add(hours, 'plan', '$plan   ', 'span');
      if (badge != null) add(hours, 'guide-badge', '$badge   ', 'span');
      add(hours, '', facts, 'span');
    }
    if (show?.id == described) return;
    describe?.cancel();
    described = show?.id;
    summary.textContent = summaries[described] ?? '';
    if (show == null || summaries.containsKey(show.id)) return;
    describe = Timer(delay('backdropDelay'), () {
      live.session.liveTv.getProgramme(show.id).then((item) {
        if (summaries.length >= guideBlockLimit) summaries.remove(summaries.keys.first);
        final words = summaries[show.id] = plainText(item.overview ?? '');
        if (described == show.id) summary.textContent = words;
      }).ignore();
    });
  }

  void select(web.HTMLElement? target) {
    if (!page.active || live.dial.open || live.options.open) return;
    page.select(
      bar
          ? tabs[tab]
          : inTools
          ? tools[selectedTool]
          : target,
    );
  }

  void draw({bool refresh = false}) {
    final list = guide.channels.value;
    final place = drawn = cursor.place.value;
    final now = live.now;
    final view = LiveWindow(
      cursor.top.toInt(),
      list.total ?? 0,
      guideMode ? place.start : cursor.earliest,
      width: live.guideWidth,
      rows: cursor.rows.ceil(),
      span: live.span,
    );
    final scrolled = view.top != window?.top || view.total != window?.total;
    final shifted = view.start != window?.start;
    window = view;
    if (!narrow && (shifted || refresh)) {
      final filter = tools[_Tool.filter]!;
      filter.lastElementChild!.textContent = describeChannelFilter(guide.filter.value);
      filter.classList.toggle('on', guide.filter.value != ChannelFilter.all);
    }
    if (guideMode && (shifted || refresh)) {
      final date = describeDay(view.start.toLocal(), today: now.toLocal());
      _writeLabel(day, date);
      tools[_Tool.day]!.lastElementChild!.textContent = date;
      final today = view.start == cursor.earliest;
      tools[_Tool.now]!.concealed = today;
      if (today && selectedTool == _Tool.now) selectedTool = _Tool.day;
      for (final (index, label) in times.indexed) {
        final time = view.start.add(guideStep * index).toLocal();
        final midnight = time.hour == 0 && time.minute == 0;
        label.classList.toggle('midnight', midnight);
        _writeLabel(label, midnight ? describeDay(time, today: now.toLocal()) : formatTime(time));
      }
      scale.concealed = view.total == 0;
      marker.concealed = view.total == 0 || now.isBefore(view.start) || !now.isBefore(view.end);
      marker.style.transform = 'translateX(${view.x(now)}px)';
    }
    if (view.total == 0) {
      rows.clear((row) => row.remove());
      if (guideMode) _band(null, null);
      final note = empty ??= add(root, 'empty');
      if (list.failure case final failure?) {
        _sign(note, failure);
      } else if (list.total == null) {
        _await(note);
      } else if (guide.filter.value != ChannelFilter.all) {
        _offer(note, t('list_no_match'), t('channels_all'));
      } else {
        _sayWith(note, 'liveTv', t('channels_none'));
      }
      return select(_lit(note));
    }
    empty?.remove();
    empty = null;

    if (scrolled) {
      track.style.transform = 'translateY(-${view.top * step}px)';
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
    // The cursor follows its channel once the new order or filter has loaded.
    if (place.row >= view.total) return select(null);
    final row = rows[place.row];
    if (guideMode && row != highlighted) {
      highlighted?.station.classList.remove('highlighted');
      highlighted = row;
      row.station.classList.add('highlighted');
    }
    final time = guideMode ? place.time ?? now : now;
    if (guideMode) _band(place.isOnChannel ? null : row.at(time)?.programme, list[place.row]);
    select(guideMode ? row.focus(time, onChannel: place.isOnChannel) : row.root);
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
      row.logo(live.session, guideMode ? 'guideLogo' : 'listLogo');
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
  int? revision, look;
  GuideCell? current;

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
      _writeLabel(name, item?.name ?? '');
      _writeLabel(number, item?.channelNumber ?? '');
      station.classList.toggle('favorite', item?.isFavorite == true);
      station.classList.toggle('has-logo', item?.channelLogo != null);
    }
    if (item == null) {
      cells = const [];
      boxes.clear((box) => box.remove());
      return;
    }
    final guide = list.guide;
    final id = item.id!;
    root.classList.toggle('playing', id == list.live.strip?.channel.id);
    if (!list.guideMode) {
      final showing = guide.lookAt(id, now);
      final cell = showing.now;
      cells = [cell];
      boxes.show([0], (_) => add(root, 'programmes'), (e) => e.remove());
      final programmes = boxes[0]..textContent = '';
      final current = add(programmes, 'live-current');
      if (list.narrow) add(current, 'station-name type-small', item.name);
      final name = add(current, cell.programme == null ? 'type-small' : 'type-label', _label(cell));
      _planMark(name, cell.programme?.plan);
      if (cell.programme case final programme?) {
        final line = add(current, 'live-until type-detail');
        add(add(line, 'progress'), 'done').style.transform = 'scaleX(${programme.progressAt(now)})';
        if (!list.narrow) add(line, '', t('until_time', {'time': liveTime(programme.end)}));
      }
      if (!list.narrow) {
        final coming = add(programmes, 'coming type-small');
        if (showing.next case final next?) {
          add(coming, '', '${liveTime(next.start)}   ', 'b');
          _planMark(add(coming, '', next.name, 'span'), next.plan);
        }
      }
      return;
    }

    if (start == view.start && revision == guide.revision.value && at(now) == current && look == list.look) return;
    revision = guide.revision.value;
    final latest = guide.cells(id, from: view.start, to: view.end);
    if (start == view.start &&
        at(now) == current &&
        look == list.look &&
        cells.length == latest.length &&
        latest.indexed.every((e) => cells[e.$1] == e.$2))
      return;
    start = view.start;
    cells = latest;
    current = at(now);
    look = list.look;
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
      final programme = cell.programme;
      final settings = list.settings;
      final gap = cell.end.isAfter(view.end) ? 0 : size('guideGap').clamp(0, width / 2);
      box.style.left = '${size('station') + left}px';
      box.style.width = '${width - gap}px';
      box.className = [
        'live-cell',
        if (box == list.page.focus) 'selected',
        if (cell.start.isBefore(view.start)) 'cut-left',
        if (cell.end.isAfter(view.end)) 'cut-right',
        if (programme == null) cell.isLoaded ? 'vacant' : 'pending',
        if (programme != null && settings.isColored.value && programme.kind != ProgrammeKind.other)
          'colored ${programme.kind.name}',
        if (cell == current) 'on-air',
        if (!cell.end.isAfter(now)) 'over',
      ].join(' ');
      box.textContent = '';
      if (width - gap < size('guideLeast') + 2 * size('guideInset')) continue;
      final text = add(box, 'guide-name', _label(cell));
      if (programme == null) continue;
      if (programme.plan != RecordingPlan.none) add(box, 'record-mark ${programme.plan.name}');
      final badge = badgeOf(programme, settings);
      final episode = episodeOf(programme);
      final hd = hdBadgeOf(programme, settings);
      if (badge == null && hd == null && episode == null) continue;
      text.classList.add('above');
      final second = add(box, 'guide-detail type-detail');
      if (badge != null) add(second, 'guide-badge', badge);
      if (hd != null) add(second, 'guide-badge', hd);
      if (episode != null) add(second, 'guide-episode', episode);
    }
  }

  String _label(GuideCell cell) => cell.programme?.name ?? (cell.isLoaded ? t('no_guide') : '');
  GuideCell? at(DateTime time) => cells.where((cell) => cell.contains(time)).firstOrNull;

  web.HTMLElement focus(DateTime time, {required bool onChannel}) {
    if (onChannel) return station;
    final cell = at(time);
    return cell == null ? station : boxes[cell.start.millisecondsSinceEpoch];
  }

  void logo(Session session, String shape) {
    if (image.hasAttribute('src')) return;
    final art = channel?.channelLogo;
    if (art == null) return;
    final uri = art.uriWithin(session.client, width: pixels(widthOf(shape)), height: pixels(heightOf(shape)));
    final missed = session.platform.missedPictures;
    void miss(web.Event _) {
      image.removeAttribute('src');
      missed.add(station, () async {
        // The row can be about another channel by then.
        if (await missed.isThere(uri) && channel?.channelLogo == art && !image.hasAttribute('src')) image.src = '$uri';
      });
    }

    image
      ..onerror = miss.toJS
      ..src = '$uri';
  }

  void remove() {
    image.removeAttribute('src');
    root.remove();
  }
}
