Name: everyfin
Version: @version@
Release: 1
Summary: Jellyfin client for films, series, live TV and music
License: MPL-2.0
URL: https://everyfin.org/
ExclusiveArch: x86_64
# The private player libraries neither provide nor require system ffmpeg or mpv.
AutoReqProv: no
Requires: hicolor-icon-theme
@requires@

%description
Watch or listen to the media on your Jellyfin server.

%global __os_install_post %{nil}
%global _build_id_links none
%install
cp -a %{_topdir}/payload/. %{buildroot}/

%files
/usr/bin/everyfin
/usr/lib/everyfin
/usr/share/applications/org.everyfin.desktop
/usr/share/icons/hicolor/scalable/apps/org.everyfin*.svg
%license /usr/share/licenses/everyfin
