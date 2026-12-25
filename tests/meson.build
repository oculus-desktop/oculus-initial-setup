test('helper compiles',
    find_program('python3'),
    args: ['-m', 'py_compile', meson.project_source_root() / 'helper' / 'oculus-initial-setup-apply'],
    # keeps the compiled file out of the source tree
    env: {'PYTHONPYCACHEPREFIX': meson.current_build_dir() / 'pycache'},
)

views = executable('test-views', 'ViewsTest.vala', program_sources, config_file,
    dependencies: dependencies,
    build_by_default: false,
)

# A bus of the test's own, on which it plays hostnamed and polkit
dbus_run_session = find_program('dbus-run-session', required: false)
if dbus_run_session.found()
    test('views', dbus_run_session, args: ['--', views], timeout: 90)
endif
