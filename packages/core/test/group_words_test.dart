import 'package:core/core.dart';
import 'package:core/group_words.dart';
import 'package:core/words.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

void main() {
  setUp(() {
    final previous = english;
    addTearDown(() => english = previous);
    english = {
      'off': 'Not at all',
      'half_second': 'A little',
      'seconds_other': '{count} seconds',
      'milliseconds': '{count} thousandths',
      'group_idle': 'Idle',
      'group_idle_help': 'Choose something',
      'group_playing': 'Plays',
      'group_paused': 'Stopped',
      'group_waiting': 'Waits',
      'group_lost': 'Gone for now',
      'group_joined': 'In {name}',
      'group_member_left': 'Without {name}',
      'group_over': 'Over',
    };
  });

  const group = Group(id: 'g1', name: 'Evening', members: ['Ada', 'Zed']);

  test('A group to join says what it does and who is in it', () {
    final other = GroupInfoDto(const {
      'GroupId': 'g1',
      'State': 'Playing',
      'Participants': ['Ada'],
    });
    expect(describeOtherGroup(other), 'Plays  ·  Ada');
  });

  test('The own group says who is in it, and what to do while it has nothing to play', () {
    expect(describeOwnGroup(group), 'Ada, Zed\nChoose something');
    expect(describeOwnGroup(group.copyWith(activity: GroupStateType.waiting)), 'Ada, Zed\nWaits');
    expect(describeOwnGroup(group.copyWith(isLost: true)), 'Ada, Zed\nGone for now');
  });

  test('Over the video only a reason to stand still is said, and who watches along with the controls', () {
    String describe(Group group, {bool hasControls = false}) => describeOverVideo(group, hasControls: hasControls);
    final playing = group.copyWith(activity: GroupStateType.playing);
    final paused = group.copyWith(activity: GroupStateType.paused);

    expect([describe(group), describe(playing), describe(paused)], ['', '', 'Stopped']);
    expect(describe(playing, hasControls: true), 'Ada, Zed');
    expect(describe(paused, hasControls: true), 'Stopped  ·  Ada, Zed');
    expect(describe(playing.copyWith(isLost: true)), 'Gone for now');
  });

  test('What happens in a group is said with the name that it is about', () {
    expect(describeGroupNotice(const GroupNotice(GroupNoticeKind.joined, name: 'Evening')), 'In Evening');
    expect(describeGroupNotice(const GroupNotice(GroupNoticeKind.memberLeft, name: 'Ada')), 'Without Ada');
    expect(describeGroupNotice(const GroupNotice(GroupNoticeKind.over)), 'Over');
  });

  test('The settings are told in words', () {
    expect(groupSteps.map(describeGroupStep), ['A little', '1 seconds', '2 seconds', '3 seconds', '5 seconds']);
    expect(groupLeads.take(2).map(describeGroupLead), ['Not at all', '50 thousandths']);
  });
}
