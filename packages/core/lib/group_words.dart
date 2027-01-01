import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'words.dart';

const _between = '  ·  ';

/// What someone may be off by before the picture skips, and how late speakers can be, in milliseconds.
const groupSteps = [500, 1000, 2000, 3000, 5000];
const groupLeads = [0, 50, 100, 150, 200, 250, 300, 400, 500];

String describeGroupStep(int milliseconds) =>
    milliseconds < 1000 ? t('half_second') : plural('seconds', milliseconds ~/ 1000);

String describeGroupLead(int milliseconds) => milliseconds == 0 ? t('off') : t('milliseconds', {'count': milliseconds});

String describeActivity(GroupStateType? activity) => switch (activity) {
  GroupStateType.playing => t('group_playing'),
  GroupStateType.paused => t('group_paused'),
  GroupStateType.waiting => t('group_waiting'),
  _ => t('group_idle'),
};

/// One to join: what it does and who is in it.
String describeOtherGroup(GroupInfoDto group) => [describeActivity(group.state), ...group.participants].join(_between);

/// The one this device is in: who else is, and what there is to know or to do.
String describeOwnGroup(Group group) => [
  _membersOf(group),
  if (group.isLost)
    t('group_lost')
  else
    group.activity == GroupStateType.idle ? t('group_idle_help') : describeActivity(group.activity),
].join('\n');

/// Why it stands still, which nobody here may have asked for. Together with the controls also who is watching.
String describeOverVideo(Group group, {required bool hasControls}) {
  final isMoving = group.activity == GroupStateType.playing || group.activity == GroupStateType.idle;
  return [
    if (group.isLost) t('group_lost') else if (!isMoving) describeActivity(group.activity),
    if (hasControls) _membersOf(group),
  ].join(_between);
}

String _membersOf(Group group) => group.members.join(', ');

String describeGroupNotice(GroupNotice notice) {
  final values = {'name': notice.name};
  return switch (notice.kind) {
    GroupNoticeKind.joined => t('group_joined', values),
    GroupNoticeKind.returned => t('group_returned', values),
    GroupNoticeKind.left => t('group_left', values),
    GroupNoticeKind.memberJoined => t('group_member_joined', values),
    GroupNoticeKind.memberLeft => t('group_member_left', values),
    GroupNoticeKind.over => t('group_over'),
    GroupNoticeKind.notAllowed => t('group_not_allowed'),
    GroupNoticeKind.refused => t('group_refused'),
    GroupNoticeKind.failed => t('group_failed'),
    GroupNoticeKind.lost => t('group_lost'),
  };
}
