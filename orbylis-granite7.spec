# Granite 7, a compat package for software not yet on Granite 9 (orbylis-granite, the main branch).
Name:           orbylis-granite7
Version:        7.9.0
Release:        %autorelease -b 4
Summary:        Granite 7, a compat version of the Granite library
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
BuildRequires:  pkgconfig(gtk4)
BuildRequires:  pkgconfig(shumate-1.0)

# This package was orbylis-granite while that name was Granite 7
Obsoletes:      orbylis-granite < 7.9.0-4

%description
Granite is a companion library for GTK and GLib that provides widgets and
convenience methods for Orbylis Desktop apps. This is Granite 7.

It originated at elementary OS (https://github.com/elementary/granite) and is
now maintained by Orbylis Desktop.

%package devel
Summary:        Development files for %{name}
Requires:       %{name}%{?_isa} = %{version}-%{release}
Requires:       pkgconfig(gtk4)
Obsoletes:      orbylis-granite-devel < 7.9.0-4

%description devel
Headers, pkg-config, Vala and GIR files for building against %{name}.

%prep
%autosetup

%build
%meson -Ddocumentation=false -Ddemo=false
%meson_build

%install
%meson_install
%find_lang granite-7

%check
appstreamcli validate --no-net %{buildroot}%{_metainfodir}/granite-7.metainfo.xml
xvfb-run -a dbus-run-session -- meson test -C %{_vpath_builddir} --print-errorlogs

%files -f granite-7.lang
%license COPYING
%{_libdir}/libgranite-7.so.7
%{_libdir}/libgranite-7.so.7.9.0
%{_libdir}/girepository-1.0/Granite-7.0.typelib
%{_datadir}/icons/hicolor/48x48/apps/io.elementary.granite-7.svg
%{_datadir}/icons/hicolor/48x48@2/apps/io.elementary.granite-7.svg
%{_metainfodir}/granite-7.metainfo.xml

%files devel
%{_includedir}/granite-7/
%{_libdir}/libgranite-7.so
%{_libdir}/pkgconfig/granite-7.pc
%{_datadir}/gir-1.0/Granite-7.0.gir
%{_datadir}/vala/vapi/granite-7.deps
%{_datadir}/vala/vapi/granite-7.vapi

%changelog
%autochangelog
