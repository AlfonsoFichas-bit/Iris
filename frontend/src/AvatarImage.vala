using Gtk;
using GLib;

/**
 * AvatarImage:
 * A widget for displaying contact avatars with fallback to initials or default icon.
 * Supports circular clipping and multiple size presets.
 */
public class AvatarImage : Gtk.Box {
    private Gtk.Image picture;
    private Gtk.Label initials_label;
    private Gtk.Image fallback_icon;
    private string? _avatar_path;
    private string? _contact_name;
    private string? _contact_jid;
    private int _size = 48;
    private bool _show_initials = true;

    public AvatarImage() {
        Object(orientation: Gtk.Orientation.VERTICAL, spacing: 0);
        set_can_focus(false);
        add_css_class("avatar-image");
        add_css_class("circular");
        set_halign(Gtk.Align.CENTER);
        set_valign(Gtk.Align.CENTER);

        picture = new Gtk.Image();
        picture.add_css_class("circular");
        picture.add_css_class("avatar-picture");
        picture.set_visible(false);
        append(picture);

        initials_label = new Gtk.Label("");
        initials_label.add_css_class("avatar-initials");
        initials_label.add_css_class("circular");
        initials_label.set_halign(Gtk.Align.CENTER);
        initials_label.set_valign(Gtk.Align.CENTER);
        initials_label.set_visible(false);
        append(initials_label);

        fallback_icon = new Gtk.Image.from_icon_name("user-identity-symbolic");
        fallback_icon.add_css_class("avatar-fallback");
        fallback_icon.add_css_class("circular");
        fallback_icon.set_visible(false);
        append(fallback_icon);

        set_size(48);
        _show_fallback();
    }

    public override void snapshot (Gtk.Snapshot snapshot) {
        float w = (float) get_width ();
        float h = (float) get_height ();
        if (w > 0 && h > 0) {
            float radius = (w < h ? w : h) / 2.0f;
            var rect = Graphene.Rect ();
            rect.init (0, 0, w, h);
            var rrect = Gsk.RoundedRect ();
            rrect.init_from_rect (rect, radius);
            snapshot.push_rounded_clip (rrect);
            base.snapshot (snapshot);
            snapshot.pop ();
        } else {
            base.snapshot (snapshot);
        }
    }

    public void set_size(int size) {
        _size = size;
        set_size_request(size, size);
        picture.set_pixel_size(size);
        initials_label.set_size_request(size, size);
        fallback_icon.set_pixel_size(size);
    }

    public void set_from_file(string? path) {
        _avatar_path = path;
        if (path != null && path != "") {
            var file = GLib.File.new_for_path(path);
            if (file.query_exists()) {
                picture.set_from_file(path);
                picture.set_pixel_size(_size);
                picture.set_visible(true);
                initials_label.set_visible(false);
                fallback_icon.set_visible(false);
                return;
            }
        }
        _show_fallback();
    }

    public void set_from_name(string? name) {
        _contact_name = name;
        if (_avatar_path == null || _avatar_path == "") {
            _show_fallback();
        }
    }

    public void set_contact_jid(string? jid) {
        _contact_jid = jid;
        if (_avatar_path == null || _avatar_path == "") {
            _show_fallback();
        }
    }

    private void _show_fallback() {
        picture.set_visible(false);

        if (_show_initials && _contact_name != null && _contact_name.strip() != "") {
            string initials = _get_initials(_contact_name);
            if (initials != "") {
                initials_label.set_label(initials);
                initials_label.set_visible(true);
                fallback_icon.set_visible(false);
                return;
            }
        }

        initials_label.set_visible(false);
        fallback_icon.set_from_icon_name("user-identity-symbolic");
        fallback_icon.set_pixel_size(_size);
        fallback_icon.set_visible(true);
    }

    private string _get_initials(string name) {
        var parts = name.strip().split(" ");
        string initials = "";
        foreach (var part in parts) {
            if (part.length > 0) {
                unichar c = part.get_char(0);
                initials += c.to_string().up();
                if (initials.char_count() >= 2) break;
            }
        }
        return initials;
    }

    public void set_show_initials(bool show) {
        _show_initials = show;
        if (_avatar_path == null || _avatar_path == "") {
            _show_fallback();
        }
    }
}
