using Gtk;
using GLib;
using Granite;

/**
 * ConversationWindow:
 * The main chat conversation view with header showing large avatar, name, status, and typing indicator.
 */
public class ConversationWindow : Gtk.Box {
    private Gtk.HeaderBar header_bar;
    private AvatarImage header_avatar;
    private Gtk.Label header_name;
    private Gtk.Label header_status;
    private Gtk.Revealer typing_revealer;
    private Gtk.Label typing_label;
    private Gtk.ScrolledWindow messages_scroll;
    private Gtk.ListBox message_list;
    private Gtk.Box composer_box;
    private Gtk.Entry composer_entry;
    private Gtk.Button send_button;
    private string _current_chat_jid = "";
    private BackendProxy _backend;

    public signal void message_sent(string jid, string text);
    public signal void chat_closed();

    public ConversationWindow(BackendProxy backend) {
        _backend = backend;
        set_orientation(Gtk.Orientation.VERTICAL);
        set_vexpand(true);
        set_hexpand(true);

        build_ui();
    }

    private void build_ui() {
        // Header bar
        header_bar = new Gtk.HeaderBar();
        header_bar.set_show_title_buttons(false);
        header_bar.set_decoration_layout("close,minimize,maximize:menu");

        // Left side: back button + avatar + name/status
        var left_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 12);
        left_box.set_valign(Gtk.Align.CENTER);

        var back_button = new Gtk.Button();
        back_button.set_icon_name("go-previous-symbolic");
        back_button.add_css_class("flat");
        back_button.clicked.connect(() => {
            chat_closed();
        });
        left_box.append(back_button);

        // Large avatar (64px)
        header_avatar = new AvatarImage();
        header_avatar.set_size(64);
        header_avatar.add_css_class("circular");
        header_avatar.add_css_class("conversation-avatar");
        left_box.append(header_avatar);

        // Name and status
        var info_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 2);
        info_box.set_valign(Gtk.Align.CENTER);

        header_name = new Gtk.Label("");
        header_name.set_halign(Gtk.Align.START);
        header_name.add_css_class("title-3");
        header_name.add_css_class("conversation-name");
        info_box.append(header_name);

        // Status with typing indicator
        var status_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 6);
        status_box.set_halign(Gtk.Align.START);

        header_status = new Gtk.Label("");
        header_status.set_halign(Gtk.Align.START);
        header_status.add_css_class("dim-label");
        header_status.add_css_class("caption");
        header_status.add_css_class("conversation-status");
        status_box.append(header_status);

        // Typing indicator revealer
        typing_revealer = new Gtk.Revealer();
        typing_revealer.set_transition_type(Gtk.RevealerTransitionType.SLIDE_RIGHT);
        typing_revealer.set_transition_duration(200);
        typing_revealer.set_reveal_child(false);

        typing_label = new Gtk.Label("escribiendo...");
        typing_label.add_css_class("dim-label");
        typing_label.add_css_class("caption");
        typing_label.add_css_class("typing-indicator");
        typing_revealer.set_child(typing_label);
        status_box.append(typing_revealer);

        info_box.append(status_box);
        left_box.append(info_box);

        header_bar.pack_start(left_box);

        // Right side: call buttons, menu
        var right_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 6);
        right_box.set_valign(Gtk.Align.CENTER);
        right_box.set_halign(Gtk.Align.END);

        var call_button = new Gtk.Button();
        call_button.set_icon_name("call-start-symbolic");
        call_button.add_css_class("flat");
        call_button.set_tooltip_text("Llamada de voz");
        right_box.append(call_button);

        var video_button = new Gtk.Button();
        video_button.set_icon_name("camera-video-symbolic");
        video_button.add_css_class("flat");
        video_button.set_tooltip_text("Videollamada");
        right_box.append(video_button);

        var menu_button = new Gtk.MenuButton();
        menu_button.set_icon_name("open-menu-symbolic");
        menu_button.add_css_class("flat");
        
        var menu_model = new GLib.Menu();
        menu_model.append("Info del contacto", "win.contact-info");
        menu_model.append("Media y archivos", "win.media-files");
        menu_model.append("Buscar en chat", "win.search-chat");
        menu_model.append("Silenciar notificaciones", "win.mute");
        menu_model.append("Limpiar chat", "win.clear-chat");

        var menu = new Gtk.PopoverMenu.from_model(menu_model);
        menu_button.set_popover(menu);
        right_box.append(menu_button);

        header_bar.pack_end(right_box);

        append(header_bar);

        // Messages area
        messages_scroll = new Gtk.ScrolledWindow();
        messages_scroll.set_vexpand(true);
        messages_scroll.set_hexpand(true);
        messages_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);
        messages_scroll.add_css_class("messages-container");

        message_list = new Gtk.ListBox();
        message_list.set_selection_mode(Gtk.SelectionMode.NONE);
        message_list.add_css_class("message-list");
        messages_scroll.set_child(message_list);

        append(messages_scroll);

        // Composer
        composer_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 6);
        composer_box.set_margin_top(8);
        composer_box.set_margin_bottom(8);
        composer_box.set_margin_start(12);
        composer_box.set_margin_end(12);
        composer_box.add_css_class("composer-container");

        var attach_button = new Gtk.Button();
        attach_button.set_icon_name("attachment-symbolic");
        attach_button.add_css_class("flat");
        attach_button.set_tooltip_text("Adjuntar archivo");
        composer_box.append(attach_button);

        composer_entry = new Gtk.Entry();
        composer_entry.set_hexpand(true);
        composer_entry.set_placeholder_text("Escribe un mensaje...");
        composer_entry.add_css_class("composer-entry");
        composer_entry.activate.connect(on_send_clicked);
        composer_box.append(composer_entry);

        send_button = new Gtk.Button.with_label("Enviar");
        send_button.add_css_class("suggested-action");
        send_button.clicked.connect(on_send_clicked);
        composer_box.append(send_button);

        append(composer_box);
    }

    public void update_header(ChatInfo chat_info) {
        _current_chat_jid = chat_info.jid;

        // Update name
        string display_name = chat_info.name;
        if (display_name == "" || display_name == chat_info.jid) {
            display_name = format_jid_for_display(chat_info.jid);
        }
        header_name.set_label(display_name);

        // Update avatar
        if (chat_info.avatar_path != null && chat_info.avatar_path != "") {
            header_avatar.set_from_file(chat_info.avatar_path);
        } else {
            header_avatar.set_from_name(display_name);
            header_avatar.set_contact_jid(chat_info.jid);
        }

        // Update status
        if (chat_info.presence != null && chat_info.presence != "") {
            header_status.set_label(chat_info.presence);
            header_status.set_visible(true);
        } else if (chat_info.is_group) {
            header_status.set_label("Grupo");
            header_status.set_visible(true);
        } else {
            header_status.set_label("En línea");
            header_status.set_visible(true);
        }
    }

    public void set_typing(bool is_typing) {
        typing_revealer.set_reveal_child(is_typing);
    }

    public void add_message(MessageInfo message) {
        var row = new Gtk.ListBoxRow();
        row.set_selectable(false);
        row.set_activatable(false);

        var bubble_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 0);
        bubble_box.set_hexpand(true);

        var message_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 2);
        message_box.set_margin_top(4);
        message_box.set_margin_bottom(4);
        message_box.set_margin_start(8);
        message_box.set_margin_end(8);

        // Message content
        var content_label = new Gtk.Label(message.text);
        content_label.set_halign(message.from_me ? Gtk.Align.END : Gtk.Align.START);
        content_label.set_wrap(true);
        content_label.set_wrap_mode(Pango.WrapMode.WORD_CHAR);
        content_label.set_selectable(true);
        content_label.add_css_class("message-bubble");
        content_label.add_css_class(message.from_me ? "message-outgoing" : "message-incoming");
        message_box.append(content_label);

        // Timestamp
        var time_label = new Gtk.Label(format_time(message.timestamp));
        time_label.set_halign(message.from_me ? Gtk.Align.END : Gtk.Align.START);
        time_label.add_css_class("message-time");
        time_label.add_css_class("caption");
        time_label.add_css_class("dim-label");
        message_box.append(time_label);

        if (message.from_me) {
            bubble_box.append(new Gtk.Box(Gtk.Orientation.HORIZONTAL, 0)); // spacer
            bubble_box.append(message_box);
            bubble_box.set_halign(Gtk.Align.END);
        } else {
            bubble_box.append(message_box);
            bubble_box.append(new Gtk.Box(Gtk.Orientation.HORIZONTAL, 0)); // spacer
            bubble_box.set_halign(Gtk.Align.START);
        }

        row.set_child(bubble_box);
        message_list.append(row);

        // Auto-scroll to bottom
        var vadj = messages_scroll.get_vadjustment();
        if (vadj != null) {
            vadj.set_value(vadj.get_upper() - vadj.get_page_size());
        }
    }

    public void clear_messages() {
        while (message_list.get_first_child() != null) {
            message_list.remove(message_list.get_first_child());
        }
    }

    private void on_send_clicked() {
        string text = composer_entry.get_text().strip();
        if (text == "" || _current_chat_jid == "") return;

        composer_entry.set_text("");
        message_sent(_current_chat_jid, text);
    }

    private string format_jid_for_display(string jid) {
        int at_index = jid.index_of("@");
        if (at_index > 0) {
            string num = jid[0:at_index];
            if (num.length >= 10) {
                return "+" + num;
            }
        }
        return jid;
    }

    private string format_time(int64 timestamp) {
        var dt = new GLib.DateTime.from_unix_utc(timestamp);
        return dt.format("%H:%M");
    }
}