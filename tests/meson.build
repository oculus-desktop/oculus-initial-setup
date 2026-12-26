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

# The test starts a bus of its own, on which it plays hostnamed and polkit
if find_program('dbus-daemon', required: false).found()
    test('views', views, timeout: 90)
endif
