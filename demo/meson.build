subdir('data')

# Everything but the application itself, which the tests build too
demo_sources = files(
    'DemoPage.vala',
    'Views/ApplicationView.vala',
    'Views/BoxView.vala',
    'Views/ControlsView.vala',
    'Views/CSSView.vala',
    'Views/DialogsView.vala',
    'Views/FormView.vala',
    'Views/HyperTextViewGrid.vala',
    'Views/LabelView.vala',
    'Views/ListsView.vala',
    'Views/MapsView.vala',
    'Views/OverlayBarView.vala',
    'Views/SettingsUrisView.vala',
    'Views/ToastView.vala',
    'Views/UtilsView.vala',
    'Views/VideoView.vala',
    'Views/WelcomeView.vala',
)
demo_resources = gresource

executable(
    meson.project_name() + '-demo',

    gresource,

    'GraniteDemo.vala',
    demo_sources,

        dependencies: [
        libgranite_dep,
        dependency('shumate-1.0')
    ],

    install: true,
)

applications_dir = join_paths(
    get_option('prefix'),
    get_option('datadir'),
    'applications'
)

install_data(
    'demo.desktop',
    rename: 'org.orbylis.' + meson.project_name() + '.demo.desktop',
    install_dir: applications_dir
)

