project('iris', 'vala', 'c', version: '0.1.0')

gtk4 = dependency('gtk4')
granite7 = dependency('granite-7')
gio = dependency('gio-2.0')
webp_deps = declare_dependency(link_args: ['-lwebp', '-lwebpdemux'])
json_glib_inc = '/usr/include/json-glib-1.0'
json_glib = declare_dependency(link_args: ['-l:libjson-glib-1.0.so.0'])

sources = files(
    'src/Application.vala',
    'src/BackendProxy.vala',
    'src/MainWindow.vala',
    'src/AvatarImage.vala',
    'src/ChatListRow.vala',
    'src/ConversationWindow.vala',
    'src/ChatManager.vala',
    'src/AnimatedWebpPaintable.vala',
    'src/webp_anim.c',
    'src/webp_anim.vapi',
)

executable('iris',
    sources,
    dependencies: [gtk4, granite7, gio, json_glib, webp_deps],
    vala_args: ['--pkg', 'json-glib-1.0', '--pkg', 'gee-0.8', '--vapidir', '/app/share/vala/vapi'],
    c_args: ['-I' + meson.current_source_dir() / 'src', '-I/usr/include/json-glib-1.0', '-I/home/rook/.local/share/flatpak/runtime/org.gnome.Sdk/x86_64/50/active/files/include/json-glib-1.0', '-I/app/include', '-I/app/include/granite-7'],
    link_args: ['-L/app/lib/x86_64-linux-gnu'],
    install: true
)

install_data('data/com.iris.App.desktop', install_dir: get_option('datadir') / 'applications')
install_data('data/com.iris.App.svg', install_dir: get_option('datadir') / 'icons/hicolor/scalable/apps')
install_data('data/send.svg', install_dir: get_option('datadir') / 'icons/hicolor/scalable/apps', rename: 'com.iris.App.send-symbolic.svg')
install_data('data/com.iris.App.Backend.service', install_dir: get_option('datadir') / 'dbus-1/services')
install_data('data/gtk/custom.css', install_dir: get_option('datadir') / 'iris/gtk')
install_data('data/gtk/iris-pattern-dark.svg', install_dir: get_option('datadir') / 'iris/gtk')
install_data('data/gtk/iris-pattern-light.svg', install_dir: get_option('datadir') / 'iris/gtk')