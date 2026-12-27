import 'dart:async';

import 'package:core/core.dart';
import 'package:test/test.dart';

import 'cast_context.dart';

/// An app with Google's code in it, on a device that knows our own page.
void checkGoogle(String description, Future<void> Function(CastContext ctx) body) =>
    check(description, body, ownPage: 'ours', path: CastPath.google);

void main() {
  group('an app with the code of Google', () {
    checkGoogle('has our own page through that alone', (ctx) async {
      expect(await ctx.cast(), isTrue);
      await ctx.play(['a']);

      expect((ctx.google.starts, ctx.remote.item!.id), (1, 'a'));
      expect(ctx.device.page, ctx.ours);
      expect(ctx.deviceWords(), isNot(contains('LAUNCH')));
      expect(ctx.lines, greaterThan(0));
    });

    checkGoogle('leaves that asleep until a device is chosen', (ctx) async {
      await ctx.play(['a'], wait: minute);
      ctx.sut.hide();
      await ctx.sut.rest();
      ctx.sut
        ..wake()
        ..show();
      await ctx.sut.rejoinCast();

      expect(ctx.google.calls, 0);
    });

    checkGoogle('leaves that asleep when they do not want any of it', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.isOn.value = false;
      await ctx.time.pass(second);
      final calls = ctx.google.calls;

      ctx.restart();
      unawaited(ctx.sut.rejoinCast());
      await ctx.time.pass(minute);

      expect((ctx.google.calls, ctx.google.quits, ctx.device.lines), (calls, 1, 0));
      expect(ctx.ours.phase, 'playing');
    });

    checkGoogle('leaves that asleep when they stop wanting it while a device is looked at', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.sut.stop();
      ctx.restart();
      ctx.sut.start();
      ctx.device.leavePage();
      ctx.lineTime = second;
      unawaited(ctx.choose());
      await ctx.time.pass(second ~/ 2);
      final calls = ctx.google.calls;

      ctx.isOn.value = false;
      await ctx.time.pass(minute);

      expect((ctx.google.calls, ctx.google.quits), (calls, 1));
    });

    checkGoogle('leaves that asleep for a speaker', (ctx) async {
      expect(await ctx.cast(speaker), isTrue);

      expect((ctx.google.calls, ctx.devices['kitchen']!.page), (0, ctx.page));
    });
  });

  group('when Google does not get there', () {
    Future<void> checkTheirs(CastContext ctx, {required Duration within}) async {
      final done = ctx.choose();
      await ctx.time.pass(within);
      expect(await done, isTrue);
      expect(ctx.news, ['connecting', 'ready']);
      expect(ctx.device.page, ctx.page);
      await ctx.play(['a']);
      expect((ctx.page.itemId, ctx.page.state, ctx.device.lines), ('a', 'PLAYING', 1));
    }

    checkGoogle('because it is not on this phone, the page of Jellyfin comes as fast as ever', (ctx) async {
      ctx.google.isThere = false;
      await checkTheirs(ctx, within: second * 3);
    });

    checkGoogle('because it does not find the device, that comes after five seconds, and at once the next time', (
      ctx,
    ) async {
      ctx.google.missing.add('den');
      await checkTheirs(ctx, within: second * 8);

      unawaited(ctx.sut.letGo());
      await ctx.time.pass(second * 8);
      final calls = ctx.google.calls;
      ctx.news.clear();
      await checkTheirs(ctx, within: second * 3);
      expect(ctx.google.calls, calls);
    });

    checkGoogle('because it fails, that comes all the same', (ctx) async {
      ctx.google.canStart = false;
      await checkTheirs(ctx, within: second * 6);
    });

    checkGoogle('with the first title, that has it', (ctx) async {
      ctx.device.isActiveInput = false;
      ctx.google.canStart = false;
      expect(await ctx.cast(), isTrue);
      expect(ctx.device.page, isNull);

      await ctx.play(['a', 'b'], start: 1, from: minute, wait: second * 8);

      expect((ctx.page.itemId, ctx.page.state), ('b', 'PLAYING'));
      expect(ctx.news, ['connecting', 'ready', 'starting', 'ready']);
    });

    checkGoogle('with a word to our page, which is there by then, that has the first title as well, and once', (
      ctx,
    ) async {
      ctx.device.isActiveInput = false;
      ctx.google.canSay = false;
      expect(await ctx.cast(), isTrue);

      await ctx.play(['a', 'b'], start: 1, from: minute, wait: second * 8);

      expect((ctx.page.itemId, ctx.page.state), ('b', 'PLAYING'));
      expect(ctx.told.where((command) => command == 'PlayNow'), hasLength(1));
      expect((ctx.google.starts, ctx.ours.phase), (1, 'ready'));
      expect(ctx.news, ['connecting', 'ready', 'starting', 'ready']);
    });

    checkGoogle('as the device is off, that is said as ever', (ctx) async {
      ctx.device.isAway = true;

      expect(await ctx.cast(), isFalse);

      expect(ctx.missed!.trouble, CastTrouble.unanswered);
      expect(ctx.google.starts, 0);
    });
  });

  group('coming back', () {
    /// A film is on, and the app begins anew.
    Future<void> comeBack(
      CastContext ctx, {
      void Function()? meanwhile,
      Duration wait = const Duration(seconds: 4),
      String userId = 'u1',
    }) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.sut.stop();
      meanwhile?.call();
      ctx.restart(userId: userId);
      unawaited(ctx.sut.rejoinCast());
      await ctx.time.pass(wait);
    }

    checkGoogle('is by our own note', (ctx) async {
      await comeBack(ctx);

      expect((ctx.google.starts, ctx.google.session!.wasThere), (2, true));
      expect(ctx.remote.item!.id, 'a');
    });

    checkGoogle('is for nobody but the person who has begun it', (ctx) async {
      await comeBack(ctx, userId: 'mum');
      expect((ctx.google.starts, ctx.device.guests.length, ctx.sut.current.value), (1, 0, null));
      expect((ctx.device.page, ctx.ours.phase), (ctx.ours, 'playing'));

      ctx.sut.stop();
      ctx.restart();
      unawaited(ctx.sut.rejoinCast());
      await ctx.time.pass(second * 4);

      expect(ctx.remote.item!.id, 'a');
    });

    checkGoogle('that only gets there after somebody else has cast leaves that alone', (ctx) async {
      await comeBack(ctx, meanwhile: () => ctx.google.findTime = second * 14, wait: second);
      ctx.google.findTime = second;
      ctx.sut.stop();
      ctx.restart(userId: 'mum');
      await ctx.cast(kitchen);
      await ctx.play(['b']);
      expect((ctx.google.starts, ctx.remote.item!.id), (2, 'b'));

      await ctx.time.pass(second * 6);

      expect((ctx.google.starts, ctx.device.lines, ctx.devices['kitchen']!.lines), (2, 0, 1));
    });

    checkGoogle('asks nothing of Google when our page is gone', (ctx) async {
      await comeBack(ctx, meanwhile: ctx.device.leavePage);

      expect((ctx.google.starts, ctx.device.page), (1, null));
      expect(ctx.sut.current.value, isNull);
    });

    checkGoogle('leaves no page there when ours goes in the last moment', (ctx) async {
      ctx.google.beforeStart = () => ctx.google.starts > 1 ? ctx.device.leavePage() : null;
      await comeBack(ctx);

      expect((ctx.google.starts, ctx.device.page), (2, null));
      expect(ctx.sut.current.value, isNull);
    });

    checkGoogle('waits for a Google that has only just woken up', (ctx) async {
      await comeBack(ctx, meanwhile: () => ctx.google.findTime = second * 9, wait: second * 12);

      expect(ctx.remote.item!.id, 'a');
    });

    checkGoogle('says nothing when Google does not get there, and does so later', (ctx) async {
      await comeBack(ctx, meanwhile: () => ctx.google.isThere = false);
      expect((ctx.sut.current.value, ctx.last?.trouble), (null, null));
      expect(ctx.device.page, ctx.ours);

      ctx.google.isThere = true;
      unawaited(ctx.sut.rejoinCast());
      await ctx.time.pass(second * 4);

      expect(ctx.remote.item!.id, 'a');
    });
  });

  group('the line of Google', () {
    checkGoogle('is let go of with a goodbye, after which a film plays on', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.sut.release(isChosen: true);
      await ctx.time.pass(second);

      expect((ctx.ours.phase, ctx.device.page, ctx.device.lines), ('playing', ctx.ours, 0));
    });

    checkGoogle('says so when it does not come back', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.device
        ..isAway = true
        ..cutLines();
      await ctx.time.pass(minute * 2);

      expect(ctx.last!.trouble, CastTrouble.gone);
    });

    checkGoogle('says so when something else has taken the device', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.device.show('other');
      await ctx.time.pass(second * 2);

      expect(ctx.last!.trouble, CastTrouble.gone);
      expect(ctx.device.page, isNot(ctx.ours));
    });

    checkGoogle('leaves nothing there when it gets to a device that nobody wants any more', (ctx) async {
      unawaited(ctx.choose());
      await ctx.time.pass(second);
      ctx.sut.release(isChosen: true);
      await ctx.time.pass(second * 8);

      expect((ctx.google.starts, ctx.device.page), (1, null));
    });
  });
}
