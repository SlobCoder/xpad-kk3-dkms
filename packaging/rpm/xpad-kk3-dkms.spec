Name:           xpad-kk3-dkms
Version:        0.1.0
Release:        1%{?dist}
Summary:        Patched Linux xpad DKMS driver for GuliKit KK3 Max
License:        GPL-2.0-or-later
URL:            https://github.com/SlobCoder/xpad-kk3-dkms
Source0:        %{name}-%{version}.tar.gz
BuildArch:      noarch

Requires:       dkms
Conflicts:      xpad-dkms

%description
Out-of-tree DKMS build of the Linux Xbox gamepad driver (xpad) based on
paroj/xpad, validating wired Xbox 360 (XTYPE_XBOX360) report headers
(0x00 0x14) and lengths (>= 20 bytes) to fix phantom USB inputs on the
GuliKit KK3 Max controller.

%prep
%autosetup -n %{name}-%{version}

%build

%install
install -d %{buildroot}%{_usrsrc}/xpad-kk3-%{version}
install -pm 0644 xpad.c Kbuild Makefile dkms.conf %{buildroot}%{_usrsrc}/xpad-kk3-%{version}/

%post
dkms add -m xpad-kk3 -v %{version} --rpm_safe_upgrade || :
dkms build -m xpad-kk3 -v %{version} || :
dkms install -m xpad-kk3 -v %{version} --force || :

%preun
dkms remove -m xpad-kk3 -v %{version} --all --rpm_safe_upgrade || :

%files
%license LICENSE
%doc README.md
%{_usrsrc}/xpad-kk3-%{version}

%changelog
* Tue Dec 15 2026 SlobCoder <slobcoder@slobcompany.com> - 0.1.0-1
- Initial release with GuliKit KK3 Max wired USB Xbox 360 packet filter
