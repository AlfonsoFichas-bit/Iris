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
                window { background-color: #fafafa; color: #181c1f; }
                window.dark { background-color: #1a1a1a; color: #e4e2e1; }
                headerbar { min-height: 48px; border: none; background-color: #f2f3f5; color: #181c1f; border-bottom: 1px solid rgba(0,0,0,0.08); }
                window.dark headerbar { background-color: #242424; color: #f0f0f0; border-bottom: 1px solid rgba(255,255,255,0.08); }
                .sidebar-header { background-color: #f2f3f5; border-right: 1px solid rgba(0,0,0,0.08); }
                window.dark .sidebar-header { background-color: #242424; border-right: 1px solid rgba(255,255,255,0.08); }
                .conversation-header { background-color: #fafafa; }
                window.dark .conversation-header { background-color: #1a1a1a; }
                .iris-title { font-weight: 700; font-size: 1.15em; }
                .conv-title-name { font-weight: 600; font-size: 1.05em; }
                .verified-badge-icon { color: #3689e6; }
                .conv-status-online { color: #68b723; font-size: 0.8em; font-weight: 500; }
                window.dark .conv-status-online { color: #89db46; }
                .chat-sidebar { background-color: #f2f3f5; border-right: 1px solid rgba(0,0,0,0.08); }
                window.dark .chat-sidebar { background-color: #242424; border-right: 1px solid rgba(255,255,255,0.08); }
                .chat-search { border-radius: 10px; padding: 6px 12px; margin: 8px 12px 6px 12px; background-color: #ffffff; border: 1px solid rgba(0,0,0,0.12); }
                window.dark .chat-search { background-color: #1b1c1c; border: 1px solid #353535; color: #f0f0f0; }
                .filter-chip { border-radius: 9999px; padding: 4px 12px; font-size: 11.5px; border: none; background: transparent; color: #717579; }
                window.dark .filter-chip { color: #a0a0a0; }
                .filter-chip.active { background-color: #ffffff; color: #181c1f; font-weight: 600; box-shadow: 0 1px 2px rgba(0,0,0,0.08); }
                window.dark .filter-chip.active { background-color: #383838; color: #ffffff; font-weight: 600; box-shadow: 0 1px 2px rgba(0,0,0,0.3); }
                .chat-list-row { border-radius: 8px; margin: 2px 4px; padding: 2px 4px; }
                .chat-list-row:selected { background-color: #e5e8ed; color: #181c1f; }
                window.dark .chat-list-row:selected { background-color: #383838; color: #f0f0f0; }
                .unread-badge { background-color: #68b723; color: #ffffff; border-radius: 9999px; padding: 0 5px; font-size: 11px; font-weight: 700; min-width: 20px; min-height: 20px; }
                .avatar-image.circular, .avatar-picture.circular { border-radius: 50%; }
                .messages-container { background-color: #f7f8f9; }
                .messages-container viewport, .messages-container list { background-color: transparent; }
                window.dark .messages-container { background-color: #131313; }
                window.dark .messages-container viewport, window.dark .messages-container list { background-color: transparent; }
                .message-bubble { border-radius: 12px; padding: 8px 12px; }
                .message-incoming { background-color: #ffffff; color: #181c1f; border-bottom-left-radius: 4px; border: 1px solid rgba(0,0,0,0.07); }
                window.dark .message-incoming { background-color: #333333; color: #f0f0f0; border-bottom-left-radius: 4px; border: 1px solid rgba(255,255,255,0.05); }
                .message-outgoing { background-color: #68b723; color: #ffffff; border-bottom-right-radius: 4px; border: 1px solid #5aa01e; }
                .receipt-check { color: #3689e6; font-size: 11px; margin-left: 4px; font-weight: 700; }
                .date-separator { background-color: rgba(0,0,0,0.06); color: #717579; border-radius: 12px; padding: 3px 12px; font-size: 11px; font-weight: 600; }
                window.dark .date-separator { background-color: rgba(255,255,255,0.08); color: #a0a0a0; }
                .code-snippet-box { background-color: #161616; color: #e4e2e1; border-radius: 8px; padding: 10px 14px; font-family: monospace; font-size: 12px; }
                .composer-container { background-color: #fafafa; border-top: 1px solid rgba(0,0,0,0.08); padding: 10px 16px; }
                window.dark .composer-container { background-color: #1a1a1a; border-top: 1px solid rgba(255,255,255,0.08); }
                .composer-entry { border-radius: 20px; padding: 8px 16px; background-color: #ffffff; border: 1px solid rgba(0,0,0,0.15); }
                window.dark .composer-entry { background-color: #1e1e1e; border: 1px solid #353535; color: #f0f0f0; }
                .send-button-circular { border-radius: 9999px; background-color: #68b723; color: #ffffff; min-width: 38px; min-height: 38px; padding: 0; border: none; }
                .send-button-circular:hover { background-color: #5aa01e; }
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