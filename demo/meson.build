# The pages, which the tests build too
demo_views = files(
    'Views/AccelLabelView.vala',
    'Views/AlertViewView.vala',
    'Views/ApplicationView.vala',
    'Views/AsyncImageView.vala',
    'Views/CSSView.vala',
    'Views/DateTimePickerView.vala',
    'Views/DialogsView.vala',
    'Views/DynamicNotebookView.vala',
    'Views/FormView.vala',
    'Views/HyperTextViewGrid.vala',
    'Views/ModeButtonView.vala',
    'Views/OverlayBarView.vala',
    'Views/SeekBarView.vala',
    'Views/SettingsView/SettingsPage.vala',
    'Views/SettingsView/SettingsView.vala',
    'Views/SettingsView/SimpleSettingsPage.vala',
    'Views/SourceListView.vala',
    'Views/StorageView.vala',
    'Views/ToastView.vala',
    'Views/UtilsView.vala',
    'Views/WelcomeView.vala',
)

executable(
    'granite-demo',

    'GraniteDemo.vala',
    demo_views,

    dependencies: [libgranite_dep],

    install: get_option('demo'),
)

if get_option('demo')
    install_data(
        'org.orbylis.granite.demo.desktop',
        install_dir: join_paths(get_option('prefix'), get_option('datadir'), 'applications')
    )
endif
