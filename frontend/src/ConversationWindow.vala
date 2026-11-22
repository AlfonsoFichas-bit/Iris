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
    private Gtk.Box attachment_preview_box;
    private Gtk.Label attachment_preview_label;
    private string? _pending_media_path = null;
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

        // Attachment preview
        attachment_preview_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);
        attachment_preview_box.set_margin_top(4);
        attachment_preview_box.set_margin_bottom(2);
        attachment_preview_box.set_margin_start(16);
        attachment_preview_box.set_margin_end(16);
        attachment_preview_box.add_css_class("attachment-preview");
        attachment_preview_box.set_visible(false);

        var preview_icon = new Gtk.Image.from_icon_name("mail-attachment-symbolic");
        attachment_preview_box.append(preview_icon);

        attachment_preview_label = new Gtk.Label("");
        attachment_preview_label.set_ellipsize(Pango.EllipsizeMode.END);
        attachment_preview_label.set_hexpand(true);
        attachment_preview_label.set_halign(Gtk.Align.START);
        attachment_preview_box.append(attachment_preview_label);

        var remove_attachment_button = new Gtk.Button();
        remove_attachment_button.set_icon_name("window-close-symbolic");
        remove_attachment_button.add_css_class("flat");
        remove_attachment_button.set_tooltip_text("Quitar adjunto");
        remove_attachment_button.clicked.connect(() => {
            clear_pending_attachment();
        });
        attachment_preview_box.append(remove_attachment_button);

        append(attachment_preview_box);

        // Composer
        composer_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 6);
        composer_box.set_margin_top(8);
        composer_box.set_margin_bottom(8);
        composer_box.set_margin_start(12);
        composer_box.set_margin_end(12);
        composer_box.add_css_class("composer-container");

        var attach_button = new Gtk.Button();
        attach_button.set_icon_name("mail-attachment-symbolic");
        attach_button.add_css_class("flat");
        attach_button.set_tooltip_text("Adjuntar archivo");
        composer_box.append(attach_button);

        // File chooser response handler
        attach_button.clicked.connect(() => {
            if (_current_chat_jid == "") return;

            var window = this.get_root() as Gtk.Window;
            var dialog = new Gtk.FileChooserNative(
                "Seleccionar archivo",
                window,
                Gtk.FileChooserAction.OPEN,
                "Adjuntar",
                "Cancelar"
            );
            var filter_image = new Gtk.FileFilter();
            filter_image.name = "Imágenes";
            filter_image.add_mime_type("image/jpeg");
            filter_image.add_mime_type("image/png");
            filter_image.add_mime_type("image/webp");
            dialog.add_filter(filter_image);

            dialog.response.connect((resp_id) => {
                if (resp_id == Gtk.ResponseType.ACCEPT) {
                    var file = dialog.get_file();
                    if (file != null) {
                        string? path = file.get_path();
                        if (path != null && path != "") {
                            _pending_media_path = path;
                            string filename = GLib.Path.get_basename(path);
                            attachment_preview_label.set_label(filename);
                            attachment_preview_box.set_visible(true);
                            composer_entry.set_placeholder_text("Añadir un comentario...");
                            composer_entry.grab_focus();
                        }
                    }
                }
                dialog.destroy();
            });

            dialog.show();
        });

        composer_entry = new Gtk.Entry();
        composer_entry.set_hexpand(true);
        composer_entry.set_placeholder_text("Escribe un mensaje...");
        composer_entry.add_css_class("composer-entry");
        composer_entry.activate.connect(on_send_clicked);
        composer_box.append(composer_entry);

        send_button = new Gtk.Button();
        send_button.add_css_class("suggested-action");
        send_button.set_tooltip_text("Enviar");
        send_button.clicked.connect(on_send_clicked);

        string?[] send_icon_paths = {
            "data/send.svg",
            "frontend/data/send.svg",
            "/usr/share/iris/send.svg",
            "/app/share/iris/send.svg"
        };
        bool send_loaded = false;
        foreach (var p in send_icon_paths) {
            var f = GLib.File.new_for_path(p);
            if (f.query_exists(null)) {
                var img = new Gtk.Image.from_file(p);
                img.set_pixel_size(18);
                send_button.set_child(img);
                send_loaded = true;
                break;
            }
        }
        if (!send_loaded) {
            send_button.set_icon_name("mail-send-symbolic");
        }
        composer_box.append(send_button);

        append(composer_box);
    }

    public void update_header(ChatInfo chat_info) {
        clear_pending_attachment();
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

        bool has_media = (message.media_path != null && message.media_path != "");
        bool is_sticker = has_media && (
            (message.media_mime != null && message.media_mime == "image/webp") ||
            message.media_path.has_suffix(".webp")
        );

        if (has_media) {
            var f = GLib.File.new_for_path(message.media_path);
            if (f.query_exists(null)) {
                var media_picture = new Gtk.Picture.for_filename(message.media_path);
                media_picture.set_content_fit(Gtk.ContentFit.SCALE_DOWN);
                media_picture.set_can_shrink(true);

                if (is_sticker) {
                    media_picture.add_css_class("media-picture-sticker");
                    media_picture.set_size_request(160, 160);
                } else {
                    media_picture.add_css_class("media-picture");
                    media_picture.set_size_request(260, 180);
                }
                message_box.append(media_picture);
            }
        }

        // Text label (for text messages or media captions)
        if (message.text != null && message.text.strip() != "") {
            var content_label = new Gtk.Label(message.text);
            content_label.set_halign(message.from_me ? Gtk.Align.END : Gtk.Align.START);
            content_label.set_wrap(true);
            content_label.set_wrap_mode(Pango.WrapMode.WORD_CHAR);
            content_label.set_selectable(true);
            if (!is_sticker) {
                content_label.add_css_class("message-bubble");
                content_label.add_css_class(message.from_me ? "message-outgoing" : "message-incoming");
            }
            message_box.append(content_label);
        } else if (!has_media) {
            var content_label = new Gtk.Label("");
            content_label.set_halign(message.from_me ? Gtk.Align.END : Gtk.Align.START);
            content_label.add_css_class("message-bubble");
            content_label.add_css_class(message.from_me ? "message-outgoing" : "message-incoming");
            message_box.append(content_label);
        }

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

    private void clear_pending_attachment() {
        _pending_media_path = null;
        if (attachment_preview_label != null) {
            attachment_preview_label.set_label("");
        }
        if (attachment_preview_box != null) {
            attachment_preview_box.set_visible(false);
        }
        if (composer_entry != null) {
            composer_entry.set_placeholder_text("Escribe un mensaje...");
        }
    }

    private void on_send_clicked() {
        if (_current_chat_jid == "") return;

        string text = composer_entry.get_text().strip();

        if (_pending_media_path != null && _pending_media_path != "") {
            string media_path = _pending_media_path;
            clear_pending_attachment();
            composer_entry.set_text("");

            string media_type = media_path.has_suffix(".webp") ? "sticker" : "image";
            try {
                _backend.send_media(_current_chat_jid, media_path, text, media_type);
            } catch (Error e) {
                warning("Failed to send media: %s", e.message);
                var toast = new Granite.Toast("Error al enviar archivo: " + e.message);
                toast.send_notification();
            }
            return;
        }

        if (text == "") return;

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