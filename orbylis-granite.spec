# Granite 9, the current Granite. Granite 7 and 6 are compat packages (orbylis-granite7, orbylis-granite6), built from
# the granite-7 and granite-6 branches of this repository.
Name:           orbylis-granite
Version:        9.0.0
Release:        %autorelease -b 18
Summary:        Companion library for GTK 4 apps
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

# Granite 9 sets the io.elementary.stylesheet theme; without it GTK falls back to its Default one.
Requires:       orbylis-stylesheet

# This package was orbylis-granite9 while orbylis-granite was Granite 7
Provides:       orbylis-granite9 = %{version}-%{release}
Provides:       orbylis-granite9%{?_isa} = %{version}-%{release}
Obsoletes:      orbylis-granite9 < 9.0.0-18

%description
Granite is a companion library for GTK and GLib that provides widgets and
convenience methods for Orbylis Desktop apps. This is Granite 9.

It originated at elementary OS (https://github.com/elementary/granite) and is
now maintained by Orbylis Desktop.

%package devel
Summary:        Development files for %{name}
Requires:       %{name}%{?_isa} = %{version}-%{release}
Requires:       pkgconfig(gtk4)
Requires:       pkgconfig(libadwaita-1)
Provides:       orbylis-granite9-devel = %{version}-%{release}
Provides:       orbylis-granite9-devel%{?_isa} = %{version}-%{release}
Obsoletes:      orbylis-granite9-devel < 9.0.0-18

%description devel
Headers, pkg-config, Vala and GIR files for building against %{name}.

%prep
%autosetup

%build
%meson -Ddocumentation=false -Ddemo=false
%meson_build

%install
%meson_install
%find_lang granite-9

%check
appstreamcli validate --no-net %{buildroot}%{_metainfodir}/granite-9.metainfo.xml
xvfb-run -a dbus-run-session -- meson test -C %{_vpath_builddir} --print-errorlogs

%files -f granite-9.lang
%license COPYING
%{_libdir}/libgranite-9.so.9
%{_libdir}/libgranite-9.so.9.0.0
%{_libdir}/girepository-1.0/Granite-9.0.typelib
%{_datadir}/icons/Granite/
%{_datadir}/icons/hicolor/48x48/apps/org.orbylis.granite-9.svg
%{_datadir}/icons/hicolor/48x48@2/apps/org.orbylis.granite-9.svg
%{_datadir}/themes/Granite/
%{_metainfodir}/granite-9.metainfo.xml

%files devel
%{_includedir}/granite-9/
%{_libdir}/libgranite-9.so
%{_libdir}/pkgconfig/granite-9.pc
%{_datadir}/gir-1.0/Granite-9.0.gir
%{_datadir}/vala/vapi/granite-9.deps
%{_datadir}/vala/vapi/granite-9.vapi

%changelog
%autochangelog
