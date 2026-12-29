# Hand maintained (scripts/gen-specs.py skips it, see EXPLICIT there): explicit %files, no catch-all globs.

Name:           oculus-initial-setup
Version:        27.0
Release:        %autorelease -b 13
Summary:        Oculus Desktop first-boot setup (systemd-homed accounts)
License:        GPL-3.0-or-later
URL:            https://github.com/oculus-desktop/oculus-initial-setup
# This spec lives in the source repository; the archive is "git archive" of the released commit
Source0:        %{name}-%{version}.tar.gz

BuildRequires:  dbus-daemon
BuildRequires:  meson
BuildRequires:  gcc
BuildRequires:  vala
BuildRequires:  gettext
BuildRequires:  desktop-file-utils
BuildRequires:  libappstream-glib
BuildRequires:  iso-codes-devel
BuildRequires:  python3
BuildRequires:  pkgconfig(gee-0.8)
BuildRequires:  pkgconfig(gio-2.0)
BuildRequires:  pkgconfig(glib-2.0)
BuildRequires:  pkgconfig(gobject-2.0)
BuildRequires:  pkgconfig(granite-9)
BuildRequires:  pkgconfig(gtk4)
BuildRequires:  pkgconfig(gtk4-wayland)
BuildRequires:  pkgconfig(gtk4-x11)
BuildRequires:  pkgconfig(json-glib-1.0)
BuildRequires:  pkgconfig(libadwaita-1)
BuildRequires:  pkgconfig(pantheon-wayland-1)
BuildRequires:  pkgconfig(polkit-gobject-1)
BuildRequires:  pkgconfig(pwquality)
BuildRequires:  pkgconfig(systemd)
BuildRequires:  pkgconfig(x11)
BuildRequires:  pkgconfig(xkbregistry)

Requires:       systemd
Requires:       polkit
Requires:       python3
Requires:       dconf
Requires:       gnome-session
Requires:       gnome-settings-daemon
Requires:       oculus-gala
Requires:       oculus-pantheon-wayland

BuildRequires:  systemd-rpm-macros

%description
First-boot setup for Oculus Desktop, which originated at elementary OS and is
now maintained by Oculus. It creates the first user account with systemd-homed
through a small root helper started via pkexec.

%prep
%autosetup

%build
%meson
%meson_build

%check
%meson_test

%install
%meson_install
%find_lang com.oculusdesktop.initial-setup

%post
%systemd_user_post com.oculusdesktop.initial-setup.service com.oculusdesktop.initial-setup.target

%preun
%systemd_user_preun com.oculusdesktop.initial-setup.service com.oculusdesktop.initial-setup.target

%postun
%systemd_user_postun com.oculusdesktop.initial-setup.service com.oculusdesktop.initial-setup.target

%files -f com.oculusdesktop.initial-setup.lang
%license COPYING
%doc README.md
%{_bindir}/com.oculusdesktop.initial-setup
%{_libexecdir}/oculus-initial-setup-apply
%{_userunitdir}/gnome-session@oculus-initial-setup.target.d/session.conf
%{_userunitdir}/com.oculusdesktop.initial-setup.compositor@wayland.service
%{_userunitdir}/com.oculusdesktop.initial-setup.service
%{_userunitdir}/com.oculusdesktop.initial-setup.target
%{_datadir}/applications/com.oculusdesktop.initial-setup.desktop
%{_datadir}/gnome-session/sessions/oculus-initial-setup.session
%{_datadir}/icons/hicolor/16x16/apps/com.oculusdesktop.initial-setup.svg
%{_datadir}/icons/hicolor/16x16@2/apps/com.oculusdesktop.initial-setup.svg
%{_datadir}/icons/hicolor/24x24/apps/com.oculusdesktop.initial-setup.svg
%{_datadir}/icons/hicolor/24x24@2/apps/com.oculusdesktop.initial-setup.svg
%{_datadir}/icons/hicolor/32x32/apps/com.oculusdesktop.initial-setup.svg
%{_datadir}/icons/hicolor/32x32@2/apps/com.oculusdesktop.initial-setup.svg
%{_datadir}/icons/hicolor/48x48/apps/com.oculusdesktop.initial-setup.svg
%{_datadir}/icons/hicolor/48x48@2/apps/com.oculusdesktop.initial-setup.svg
%{_datadir}/icons/hicolor/64x64/apps/com.oculusdesktop.initial-setup.svg
%{_datadir}/icons/hicolor/64x64@2/apps/com.oculusdesktop.initial-setup.svg
%{_datadir}/icons/hicolor/128x128/apps/com.oculusdesktop.initial-setup.svg
%{_datadir}/icons/hicolor/128x128@2/apps/com.oculusdesktop.initial-setup.svg
%{_datadir}/metainfo/com.oculusdesktop.initial-setup.metainfo.xml
%{_datadir}/polkit-1/actions/com.oculusdesktop.initial-setup.policy
%{_datadir}/polkit-1/rules.d/com.oculusdesktop.initial-setup.rules
%{_datadir}/wayland-sessions/oculus-initial-setup.desktop

%changelog
%autochangelog
