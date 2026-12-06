# Oculus Initial Setup

First-boot setup for [Oculus Desktop](https://oculusdesktop.com/), a downstream fork of
[elementary/initial-setup](https://github.com/elementary/initial-setup) (`main`). Pages: language, keyboard layout,
network, device name and user account. Accounts are created with **systemd-homed** (`homectl create`, encrypted LUKS home;
an unencrypted subvolume/directory only after the user confirms) by the root helper `oculus-initial-setup-apply`, started through pkexec
(polkit action `com.oculusdesktop.initial-setup.apply`); it also writes the locale and keyboard defaults and the
`/var/lib/oculus/initial-setup.done` stamp.

The setup session (`session/`) is a gnome-session + gala (`GALA_SESSION_TYPE=installer`) session meant to be run
by greetd as the `oculus-setup` system user while the stamp does not exist yet (see `oculus-desktop/os-image`).

Changes are kept downstream; elementary does not accept AI-assisted patches.

    meson setup build --prefix=/usr && ninja -C build test
