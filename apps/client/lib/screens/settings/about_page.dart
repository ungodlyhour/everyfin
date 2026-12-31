import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../app.dart';
import '../../components/load_view.dart';
import '../../components/observe.dart';
import '../../components/qr_view.dart';
import '../../components/reading_page.dart';
import '../../components/setting_list.dart';
import '../../components/step_page.dart';
import '../../components/tmdb_logo.dart';
import '../../constants.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../licences.dart';
import '../../platform/platform.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../new_version/new_version_panel.dart';
import '../open_page.dart';
import '../send_report.dart';
import '../web_pages.dart';
import 'settings_page.dart';

const _codeSize = 180.0;

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  /// Nobody can point the camera of a phone at its own screen.
  static bool _opensCode(BuildContext context) =>
      StepPage.suits(context) && ServicesScope.of(context).platform.otherApps != null;

  static List<SettingGroup> groupsIn(BuildContext context) {
    final Services(:versions, :platform) = ServicesScope.of(context);
    final debug = SessionScope.of(context).debugInformation;
    return [
      if (versions != null && versions.state.value.way != null)
        SettingGroup(
          title: t('about_versions'),
          _newVersionRows(versions, versions.state.value, canInstall: versions.canHave && !platform.isInCar),
        ),
      SettingGroup(title: t('about_help'), [
        if (debug.until.value case final DateTime end)
          SettingRow(
            label: t('debug_until', {'time': formatDateTime(end)}),
            detail: () => t('debug_off_here'),
            onSelect: (_) => debug.turnOff(),
          ),
        SettingRow(
          label: t('report_send'),
          detail: () => t('report_send_detail'),
          onSelect: (context) => unawaited(reportToServer(context)),
        ),
      ]),
      SettingGroup(title: t('about_papers'), [
        SettingRow(
          label: t('privacy'),
          detail: () => privacyAddress,
          leadsOn: true,
          onSelect: (context) => hasBrowser(context)
              ? openPage(context, Uri.parse('https://$privacyAddress'))
              : Navigator.of(context).push(settingsRoute<void>(const _PrivacyPage())),
        ),
        SettingRow(
          label: t('licences'),
          detail: () => t('licences_detail'),
          leadsOn: true,
          onSelect: (context) => Navigator.of(context).push(settingsRoute<void>(const _LicencesPage())),
        ),
        if (_opensCode(context))
          SettingRow(
            label: t('source_code'),
            detail: () => sourceAddress,
            leadsOn: true,
            onSelect: (context) => openPage(context, Uri.parse('https://$sourceAddress')),
          ),
      ]),
    ];
  }

  static List<SettingRow> _newVersionRows(NewVersions versions, VersionState state, {required bool canInstall}) => [
    SettingRow(
      label: t('new_version_look'),
      detail: () => _describeLook(state),
      onSelect: (_) => unawaited(versions.look()),
    ),
    if (state.newer case final Release newer when canInstall)
      SettingRow(
        label: t('new_version_offer', {'app': appTitle, 'version': '${newer.version}'}),
        detail: () => newer.news,
        leadsOn: true,
        onSelect: showNewVersion,
      ),
  ];

  static String _describeLook(VersionState state) => switch (state) {
    VersionState(isLooking: true) => t('new_version_looking'),
    VersionState(hasFailed: true) => t('new_version_unknown'),
    VersionState(lookedAt: null) => t('new_version_never'),
    VersionState(newer: null, :final lookedAt?) => t('new_version_newest', {
      'time': formatDateTime(lookedAt.toLocal()),
    }),
    VersionState(:final newer?, :final lookedAt?) => t('new_version_out', {
      'version': '${newer.version}',
      'time': formatDateTime(lookedAt.toLocal()),
    }),
  };

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  late final Services _services = ServicesScope.of(context);

  @override
  void initState() {
    super.initState();
    unawaited(_services.versions?.open());
  }

  @override
  Widget build(BuildContext context) => ObserveAll([
    SessionScope.of(context).debugInformation.until,
    ?_services.versions?.state,
    ?_services.platform.car?.state,
  ], builder: _buildPage);

  Widget _buildPage(BuildContext context) => SettingsPage(
    title: appTitle,
    detail: _describeDevice(_services),
    text: t('about_text', {'app': appName, 'address': sourceAddress}),
    aside: AboutPage._opensCode(context) ? null : const QrView('https://$sourceAddress', size: _codeSize),
    notice: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        const TmdbLogo(width: 100),
        Text(t('about_tmdb'), style: TextStyles.small),
      ],
    ),
    groups: AboutPage.groupsIn(context),
  );
}

/// For a device without a browser that anybody would read it in.
class _PrivacyPage extends StatelessWidget {
  const _PrivacyPage();

  @override
  Widget build(BuildContext context) => SettingsPage(
    title: t('privacy'),
    text: t('privacy_text', {'app': appName, 'address': privacyAddress}),
    aside: const QrView('https://$privacyAddress', size: _codeSize),
  );
}

/// Which version runs on which device, and that there is a newer one. More than that is said to nobody who did not ask.
String describeVersion(Services services) {
  final running = t('about_version', {'version': appVersion, 'name': services.platform.deviceName});
  return switch (services.versions?.state.value.newer) {
    final Release newer => t('about_version_out', {'about': running, 'version': '${newer.version}'}),
    null => running,
  };
}

String _describeDevice(Services services) => [
  describeVersion(services),
  services.platform.capabilities.hdr.isEmpty
      ? t('no_hdr')
      : t('about_hdr', {'kinds': services.platform.capabilities.hdr.map(formatHdr).join(', ')}),
].join('\n');

class _LicencesPage extends StatelessWidget {
  const _LicencesPage();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.background,
    child: LoadView(
      load: readLicences,
      builder: (context, licences) => SettingsPage(
        title: t('licences'),
        rows: [
          for (final licence in licences)
            SettingRow(
              label: licence.name,
              leadsOn: true,
              onSelect: (context) => Navigator.of(context).push(settingsRoute<void>(_LicencePage(licence: licence))),
            ),
        ],
      ),
    ),
  );
}

class _LicencePage extends StatelessWidget {
  const _LicencePage({required this.licence});

  static const _indent = 24.0;

  final Licence licence;

  /// Licences are in English.
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: ReadingPage(
      title: licence.name,
      spacing: 14,
      children: [
        for (final (index, text) in licence.texts.indexed) ...[
          if (index > 0) Container(height: 2, color: Palette.surfaceRaised),
          for (final paragraph in text.paragraphs) _paragraph(paragraph),
        ],
      ],
    ),
  );

  Widget _paragraph(LicenseParagraph paragraph) {
    final isCentred = paragraph.indent == LicenseParagraph.centeredIndent;
    return Padding(
      padding: EdgeInsets.only(left: isCentred ? 0 : paragraph.indent * _indent),
      child: Text(paragraph.text, textAlign: isCentred ? TextAlign.center : TextAlign.left, style: TextStyles.small),
    );
  }
}
