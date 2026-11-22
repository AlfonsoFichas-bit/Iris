using Gtk;
using GLib;

/**
 * Application:
 * Main application class that loads custom CSS and creates the main window.
 * Follows system light/dark theme preference automatically.
 */
public class Application : Gtk.Application {
    private MainWindow? window;
    private Gtk.CssProvider? css_provider;
    private Gtk.Settings? settings;

    public Application () {
        Object (application_id: "com.iris.App", flags: ApplicationFlags.FLAGS_NONE);
    }

    protected override void startup () {
        base.startup ();

        settings = Gtk.Settings.get_default ();

        sync_theme ();

        var granite_settings = Granite.Settings.get_default ();
        if (granite_settings != null) {
            granite_settings.notify["prefers-color-scheme"].connect (() => {
                sync_theme ();
            });
        }

        try {
            var schema_source = GLib.SettingsSchemaSource.get_default ();
            if (schema_source != null && schema_source.lookup ("org.gnome.desktop.interface", true) != null) {
                var gnome_settings = new GLib.Settings ("org.gnome.desktop.interface");
                gnome_settings.changed["color-scheme"].connect (() => {
                    sync_theme ();
                });
            }
        } catch (Error e) {
            // Ignore schema error
        }
    }

    private void sync_theme () {
        if (settings == null) {
            settings = Gtk.Settings.get_default ();
        }
        if (settings == null) return;

        bool prefer_dark = false;

        // 1. Granite.Settings
        var granite_settings = Granite.Settings.get_default ();
        if (granite_settings != null) {
            if (granite_settings.prefers_color_scheme == Granite.Settings.ColorScheme.DARK) {
                prefer_dark = true;
            }
        }

        // 2. GNOME / FreeDesktop portal fallback
        if (!prefer_dark) {
            try {
                var schema_source = GLib.SettingsSchemaSource.get_default ();
                if (schema_source != null && schema_source.lookup ("org.gnome.desktop.interface", true) != null) {
                    var gnome_settings = new GLib.Settings ("org.gnome.desktop.interface");
                    string scheme = gnome_settings.get_string ("color-scheme");
                    if (scheme == "prefer-dark") {
                        prefer_dark = true;
                    }
                }
            } catch (Error e) {
                // Ignore
            }
        }

        settings.set_property ("gtk-application-prefer-dark-theme", prefer_dark);

        // Update Granite StyleManager if available
        var style_manager = Granite.StyleManager.get_default ();
        if (style_manager != null) {
            style_manager.color_scheme = prefer_dark ? Granite.Settings.ColorScheme.DARK : Granite.Settings.ColorScheme.LIGHT;
        }

        if (window != null) {
            if (prefer_dark) {
                window.add_css_class ("dark");
            } else {
                window.remove_css_class ("dark");
            }
        }
    }

    protected override void activate () {
        load_css();

        if (window == null) {
            window = new MainWindow (this);
        }
        sync_theme ();
        window.present ();
    }

    private void load_css () {
        css_provider = new Gtk.CssProvider ();

        // Try multiple possible paths for the CSS file
        string?[] css_paths = {
            "/usr/share/iris/gtk/custom.css",
            "/app/share/iris/gtk/custom.css",
            GLib.Environment.get_variable("IRIS_CSS_PATH"),
            "data/gtk/custom.css",
            "../data/gtk/custom.css",
            "frontend/data/gtk/custom.css",
            GLib.Path.build_filename(GLib.Path.get_dirname(GLib.Environment.get_current_dir()), "..", "share", "iris", "gtk", "custom.css")
        };

        bool loaded = false;
        foreach (var path in css_paths) {
            if (path != null && path != "") {
                var css_file = GLib.File.new_for_path(path);
                if (css_file.query_exists(null)) {
                    try {
                        css_provider.load_from_file(css_file);
                        loaded = true;
                        stderr.printf("Loaded CSS from: %s\n", path);
                        break;
                    } catch (Error e) {
                        stderr.printf("Failed to load CSS from %s: %s\n", path, e.message);
                    }
                }
            }
        }

        if (!loaded) {
            // Fallback to embedded CSS
            string embedded_css = """
                /* Minimal embedded fallback CSS - uses semantic colors for theme adaptation */
                .avatar-image.circular, .avatar-picture.circular { border-radius: 50%; }
                .unread-badge { background-color: @granite_accent_bg_color; color: @granite_accent_fg_color; border-radius: 10px; padding: 2px 6px; font-size: 0.7em; font-weight: 600; min-width: 20px; }
                .message-bubble { border-radius: 12px; padding: 8px 12px; max-width: 70%; box-shadow: 0 1px 2px alpha(@theme_fg_color, 0.1); }
                .message-incoming { background-color: @theme_base_color; border-bottom-left-radius: 4px; }
                .message-outgoing { background-color: @granite_accent_bg_color; color: @granite_accent_fg_color; border-bottom-right-radius: 4px; }
                .conversation-avatar { box-shadow: 0 2px 8px alpha(@theme_fg_color, 0.15); }
                .chat-list-row:hover { background-color: alpha(@theme_selected_bg_color, 0.12); }
                .chat-list-row:selected { background-color: @theme_selected_bg_color; color: @theme_selected_fg_color; }
                .chat-list-row.has-unread { font-weight: 600; }
                .dim-label { color: @theme_fg_color; opacity: 0.6; }
                headerbar { background-color: @headerbar_bg_color; border-bottom: 1px solid @borders; color: @headerbar_fg_color; }
                headerbar button.flat { color: @headerbar_fg_color; }
                headerbar button.flat:hover { background-color: alpha(@headerbar_fg_color, 0.1); }
            """;
            css_provider.load_from_data(embedded_css.data);
            stderr.printf("Using embedded fallback CSS\n");
        }

        // Apply CSS provider to display
        var display = Gdk.Display.get_default();
        if (display != null && css_provider != null) {
            Gtk.StyleContext.add_provider_for_display(display, css_provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
        }
    }

    public static int main (string[] args) {
        return new Application ().run (args);
    }
}