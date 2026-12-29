# Granite 6 (GTK 3), a compat package for apps still on GTK 3. Current apps use Granite 9 (orbylis-granite).
Name:           orbylis-granite6
Version:        6.3.0
Release:        %autorelease -b 2
Summary:        Granite 6 (GTK 3), a compat version of the Granite library
# The library's sources carry these licenses; the metainfo file is CC0-1.0
License:        LGPL-3.0-or-later AND LGPL-2.1-or-later AND GPL-2.0-or-later AND GPL-3.0-or-later AND CC0-1.0
URL:            https://github.com/orbylis/orbylis-granite
# This spec lives in the source repository; the archive is "git archive" of the released commit
Source0:        %{name}-%{version}.tar.gz

BuildRequires:  dbus-daemon
BuildRequires:  gcc
BuildRequires:  gettext
BuildRequires:  /usr/bin/appstreamcli
BuildRequires:  meson
BuildRequires:  sassc
BuildRequires:  vala
BuildRequires:  xorg-x11-server-Xvfb
BuildRequires:  pkgconfig(gee-0.8)
BuildRequires:  pkgconfig(gio-2.0)
BuildRequires:  pkgconfig(gio-unix-2.0)
BuildRequires:  pkgconfig(glib-2.0)
BuildRequires:  pkgconfig(gobject-2.0)
BuildRequires:  pkgconfig(gobject-introspection-1.0)
BuildRequires:  pkgconfig(gtk+-3.0)

%description
Granite is a companion library for GTK and GLib that provides widgets and
convenience methods for Orbylis Desktop apps. This is Granite 6, for GTK 3.

It originated at elementary OS (https://github.com/elementary/granite) and is
now maintained by Orbylis Desktop.

%package devel
Summary:        Development files for %{name}
Requires:       %{name}%{?_isa} = %{version}-%{release}
Requires:       pkgconfig(gtk+-3.0)

%description devel
Headers, pkg-config, Vala and GIR files for building against %{name}.

%prep
%autosetup

%build
%meson -Ddocumentation=false -Ddemo=false
%meson_build

%install
%meson_install
%find_lang granite

%check
appstreamcli validate --no-net %{buildroot}%{_metainfodir}/granite.appdata.xml
# GTK 3 loads SVG icons through glycin, whose sandbox cannot start in a build container, so only the tests that draw
# no icon run here. The repository's Test workflow runs all of them.
xvfb-run -a dbus-run-session -- meson test -C %{_vpath_builddir} --print-errorlogs services

%files -f granite.lang
%license COPYING
%{_libdir}/libgranite.so.6
%{_libdir}/libgranite.so.6.3.0
%{_libdir}/girepository-1.0/Granite-1.0.typelib
%{_datadir}/icons/hicolor/16x16/actions/appointment.svg
%{_datadir}/icons/hicolor/16x16/actions/open-menu.svg
%{_datadir}/icons/hicolor/22x22/actions/open-menu.svg
%{_datadir}/icons/hicolor/24x24/actions/appointment.svg
%{_datadir}/icons/hicolor/24x24/actions/open-menu.svg
%{_datadir}/icons/hicolor/32x32/actions/open-menu.svg
%{_datadir}/icons/hicolor/48x48/actions/open-menu.svg
%{_datadir}/icons/hicolor/scalable/actions/open-menu-symbolic.svg
%{_metainfodir}/granite.appdata.xml

%files devel
%{_includedir}/granite/
%{_libdir}/libgranite.so
%{_libdir}/pkgconfig/granite.pc
%{_datadir}/gir-1.0/Granite-1.0.gir
%{_datadir}/vala/vapi/granite.deps
%{_datadir}/vala/vapi/granite.vapi

%changelog
%autochangelog
