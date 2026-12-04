schemadir = get_option('datadir') / 'glib-2.0' / 'schemas'
prefix = get_option('prefix')
systemd_userunitdir = systemd_dep.get_pkgconfig_variable('systemduserunitdir')

install_data(
    'oculus-initial-setup.desktop',
    install_dir: get_option('datadir') / 'wayland-sessions'
)

install_data(
    'oculus-initial-setup.session',
    install_dir: get_option('datadir') / 'gnome-session' / 'sessions'
)

service_config = configuration_data()
service_config.set('bindir', prefix / get_option('bindir'))

configure_file(
    input: 'compositor@wayland.service.in',
    output: 'com.oculusdesktop.initial-setup.compositor@wayland.service',
    install: true,
    install_dir: systemd_userunitdir,
    configuration: service_config
)

install_data(
    'oculus-initial-setup.target',
    rename: 'com.oculusdesktop.initial-setup.target',
    install_dir: systemd_userunitdir
)

configure_file(
    input: 'oculus-initial-setup.service.in',
    output: 'com.oculusdesktop.initial-setup.service',
    configuration: service_config,
    install: true,
    install_dir: systemd_userunitdir
)

install_data(
    'session.conf',
    install_dir: systemd_userunitdir / 'gnome-session@oculus-initial-setup.target.d',
)
