using Gtk;
using GLib;
using Json;

/**
 * ChatListRow:
 * A Gtk.ListBoxRow representing a chat in the chat list.
 * Displays avatar, name, last message preview, timestamp, and unread badge.
 */
public class ChatListRow : Gtk.ListBoxRow {
    private AvatarImage avatar;
    private Gtk.Label name_label;
    private Gtk.Label preview_label;
    private Gtk.Label timestamp_label;
    private Gtk.Label? unread_badge;
    private Gtk.Box main_box;
    private Gtk.Box content_box;
    private Gtk.Box right_box;
    private string _chat_jid = "";
    private ChatInfo _chat_info;

    public ChatListRow() {
        set_activatable(true);
        set_selectable(true);
        add_css_class("chat-list-row");

        build_ui();
    }

    private void build_ui() {
        main_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 10);
        main_box.set_margin_top(6);
        main_box.set_margin_bottom(6);
        main_box.set_margin_start(8);
        main_box.set_margin_end(8);
        set_child(main_box);

        // Avatar (44px)
        avatar = new AvatarImage();
        avatar.set_size(44);
        avatar.add_css_class("circular");
        main_box.append(avatar);

        // Content area (name + preview)
        content_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 2);
        content_box.set_hexpand(true);
        content_box.set_vexpand(true);
        content_box.set_valign(Gtk.Align.CENTER);
        main_box.append(content_box);

        // Name label
        name_label = new Gtk.Label("");
        name_label.set_halign(Gtk.Align.START);
        name_label.set_ellipsize(Pango.EllipsizeMode.END);
        name_label.add_css_class("title-4");
        name_label.add_css_class("chat-name");
        content_box.append(name_label);

        // Preview label (last message)
        preview_label = new Gtk.Label("");
        preview_label.set_halign(Gtk.Align.START);
        preview_label.set_ellipsize(Pango.EllipsizeMode.END);
        preview_label.add_css_class("dim-label");
        preview_label.add_css_class("chat-preview");
        preview_label.set_lines(1);
        content_box.append(preview_label);

        // Right side (timestamp + unread badge)
        right_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 4);
        right_box.set_valign(Gtk.Align.CENTER);
        right_box.set_halign(Gtk.Align.END);
        main_box.append(right_box);

        // Timestamp
        timestamp_label = new Gtk.Label("");
        timestamp_label.set_halign(Gtk.Align.END);
        timestamp_label.add_css_class("caption");
        timestamp_label.add_css_class("dim-label");
        timestamp_label.add_css_class("chat-timestamp");
        right_box.append(timestamp_label);

        // Unread badge (initially hidden)
        unread_badge = new Gtk.Label("");
        unread_badge.set_halign(Gtk.Align.END);
        unread_badge.set_valign(Gtk.Align.CENTER);
        unread_badge.add_css_class("unread-badge");
        unread_badge.set_visible(false);
        unread_badge.set_margin_top(2);
        right_box.append(unread_badge);
    }

    public void bind_chat(ChatInfo chat_info) {
        _chat_info = chat_info;
        _chat_jid = chat_info.jid;

        // Set name
        string display_name = chat_info.name;
        if (display_name == "" || display_name == chat_info.jid) {
            // Fallback to formatted JID if name is not available
            display_name = format_jid_for_display(chat_info.jid);
        }
        name_label.set_label(display_name);

        // Set avatar
        if (chat_info.avatar_path != null && chat_info.avatar_path != "") {
            avatar.set_from_file(chat_info.avatar_path);
        } else {
            avatar.set_from_name(display_name);
            avatar.set_contact_jid(chat_info.jid);
        }

        // Set preview (last message text)
        string preview = chat_info.last_msg_text ?? "";
        if (preview != "") {
            preview_label.set_label(preview);
            preview_label.set_visible(true);
        } else {
            preview_label.set_label("");
            preview_label.set_visible(false);
        }

        // Set timestamp
        if (chat_info.last_ts > 0) {
            timestamp_label.set_label(format_timestamp(chat_info.last_ts));
            timestamp_label.set_visible(true);
        } else {
            timestamp_label.set_label("");
            timestamp_label.set_visible(false);
        }

        // Set unread badge
        if (chat_info.unread > 0) {
            unread_badge?.set_label(chat_info.unread.to_string());
            unread_badge?.set_visible(true);
            add_css_class("has-unread");
            timestamp_label.add_css_class("timestamp-unread");
        } else {
            unread_badge?.set_label("");
            unread_badge?.set_visible(false);
            remove_css_class("has-unread");
            timestamp_label.remove_css_class("timestamp-unread");
        }

        // Update row name for identification
        set_name(chat_info.jid);
    }

    public void update_unread(int count) {
        if (count > 0) {
            unread_badge?.set_label(count.to_string());
            unread_badge?.set_visible(true);
            add_css_class("has-unread");
            timestamp_label.add_css_class("timestamp-unread");
        } else {
            unread_badge?.set_label("");
            unread_badge?.set_visible(false);
            remove_css_class("has-unread");
            timestamp_label.remove_css_class("timestamp-unread");
        }
        _chat_info.unread = count;
    }

    public void update_avatar(string avatar_path) {
        if (avatar_path != null && avatar_path != "") {
            avatar.set_from_file(avatar_path);
        } else {
            string name = _chat_info.name != "" ? _chat_info.name : _chat_jid;
            avatar.set_from_name(name);
            avatar.set_contact_jid(_chat_jid);
        }
        _chat_info.avatar_path = avatar_path;
    }

    public void update_last_message(string text, int64 timestamp) {
        if (text != "") {
            preview_label.set_label(text);
            preview_label.set_visible(true);
        }
        if (timestamp > 0) {
            timestamp_label.set_label(format_timestamp(timestamp));
            timestamp_label.set_visible(true);
        }
        _chat_info.last_msg_text = text;
        _chat_info.last_ts = timestamp;
    }

    public string get_chat_jid() {
        return _chat_jid;
    }

    public ChatInfo get_chat_info() {
        return _chat_info;
    }

    private string format_jid_for_display(string jid) {
        // Extract phone number from JID: "5491123456789@s.whatsapp.net" -> "+54 9 11 2345-6789"
        int at_index = jid.index_of("@");
        if (at_index > 0) {
            string num = jid[0:at_index];
            if (num.length >= 10) {
                // Basic international format
                return "+" + num;
            }
        }
        return jid;
    }

    private string format_timestamp(int64 timestamp) {
        var now = new GLib.DateTime.now_local();
        var msg_time = new GLib.DateTime.from_unix_local(timestamp);

        // Check if today
        if (now.get_year() == msg_time.get_year() && now.get_day_of_year() == msg_time.get_day_of_year()) {
            return msg_time.format("%H:%M");
        }

        // Check if yesterday
        var yesterday = now.add_days(-1);
        if (yesterday.get_year() == msg_time.get_year() && yesterday.get_day_of_year() == msg_time.get_day_of_year()) {
            return "Ayer";
        }

        // Less than 7 days
        int64 diff_days = (now.to_unix() - msg_time.to_unix()) / 86400;
        if (diff_days < 7 && diff_days >= 0) {
            return msg_time.format("%a");
        }

        // Older - show dd/MM
        return msg_time.format("%d/%m");
    }
}