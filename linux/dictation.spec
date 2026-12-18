Name: %{component}
Version: 0.2.15
Release: 0.1.linux
Summary: Optional offline dictation for Dianmo
URL: https://github.com/yzfly/dianmo
AutoReqProv: no
%if "%{component}" == "dianmo-qwen-model"
License: Apache-2.0
BuildArch: noarch
%else
License: GPL-3.0-only AND Apache-2.0 AND MIT
Requires: dianmo-qwen-model = %{version}-%{release}, pulseaudio-utils, libstdc++, libgcc, glibc
%endif
%global __os_install_post %{nil}
%global _build_id_links none
%description
Dianmo optional Qwen3-ASR-0.6B dictation component.
%install
mkdir -p "%{buildroot}"
cp -a "$DIANMO_APPDIR/usr" "%{buildroot}/"
%files
/usr/share/doc/%{name}
%if "%{component}" == "dianmo-qwen-model"
/usr/share/dianmo/model
%else
/usr/libexec/dianmo/qwen
%endif
