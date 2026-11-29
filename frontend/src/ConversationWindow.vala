using Gtk;
using GLib;
using Granite;

/**
 * ConversationWindow:
 * The chat conversation view with messages stream and input composer.
 * Designed according to elementary OS Granite and GTK4 guidelines.
 */
public class ConversationWindow : Gtk.Box {
    private Gtk.ScrolledWindow messages_scroll;
    private Gtk.ListBox message_list;
    private Gtk.Box composer_box;
    private Gtk.Entry composer_entry;
    private Gtk.Button send_button;
    private Gtk.Box attachment_preview_box;
    private Gtk.Label attachment_preview_label;
    private string? _pending_media_path = null;
    private string _current_chat_jid = "";
    private bool _current_is_group = false;
    private string _last_day_id = "";
    private string _last_sender_id = "";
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
        // Messages scroll area - extends directly to top (titlebar is on MainWindow)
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

        // Attachment preview bar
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
        remove_attachment_button.add_css_class("circular");
        remove_attachment_button.set_tooltip_text("Quitar adjunto");
        remove_attachment_button.clicked.connect(() => {
            clear_pending_attachment();
        });
        attachment_preview_box.append(remove_attachment_button);

        append(attachment_preview_box);

        // Composer / Input dock
        composer_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);
        composer_box.set_margin_top(6);
        composer_box.set_margin_bottom(8);
        composer_box.set_margin_start(12);
        composer_box.set_margin_end(12);
        composer_box.add_css_class("composer-container");

        // Attachment button
        var attach_button = new Gtk.Button();
        attach_button.set_icon_name("mail-attachment-symbolic");
        attach_button.add_css_class("flat");
        attach_button.add_css_class("circular");
        attach_button.add_css_class("composer-action-btn");
        attach_button.set_valign(Gtk.Align.CENTER);
        attach_button.set_halign(Gtk.Align.CENTER);
        attach_button.set_size_request(36, 36);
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

        // Text entry
        composer_entry = new Gtk.Entry();
        composer_entry.set_hexpand(true);
        composer_entry.set_width_chars(15);
        composer_entry.set_placeholder_text("Escribe un mensaje...");
        composer_entry.add_css_class("composer-entry");
        composer_entry.activate.connect(on_send_clicked);
        composer_box.append(composer_entry);

        // Emoji button
        var emoji_button = new Gtk.Button();
        emoji_button.set_icon_name("face-smile-symbolic");
        emoji_button.add_css_class("flat");
        emoji_button.add_css_class("circular");
        emoji_button.add_css_class("composer-action-btn");
        emoji_button.set_valign(Gtk.Align.CENTER);
        emoji_button.set_halign(Gtk.Align.CENTER);
        emoji_button.set_size_request(36, 36);
        emoji_button.set_tooltip_text("Emojis");
        composer_box.append(emoji_button);

        // Mic button
        var mic_button = new Gtk.Button();
        mic_button.set_icon_name("audio-input-microphone-symbolic");
        mic_button.add_css_class("flat");
        mic_button.add_css_class("circular");
        mic_button.add_css_class("composer-action-btn");
        mic_button.set_valign(Gtk.Align.CENTER);
        mic_button.set_halign(Gtk.Align.CENTER);
        mic_button.set_size_request(36, 36);
        mic_button.set_tooltip_text("Mensaje de voz");
        composer_box.append(mic_button);

        // Circular send button
        send_button = new Gtk.Button();
        send_button.add_css_class("send-button-circular");
        send_button.add_css_class("circular");
        send_button.set_valign(Gtk.Align.CENTER);
        send_button.set_halign(Gtk.Align.CENTER);
        send_button.set_size_request(38, 38);
        send_button.set_tooltip_text("Enviar");
        send_button.clicked.connect(on_send_clicked);

        var send_img = new Gtk.Image.from_icon_name("document-send-symbolic");
        send_img.set_pixel_size(18);
        send_button.set_child(send_img);

        composer_box.append(send_button);

        append(composer_box);
    }

    public void update_header(ChatInfo chat_info) {
        clear_pending_attachment();
        _current_chat_jid = chat_info.jid;
        _current_is_group = chat_info.is_group;
    }

    public void set_typing(bool is_typing) {
        // Typing indicator is handled in MainWindow right header or stream
    }

    private string get_day_identifier(int64 timestamp) {
        var msg_time = new GLib.DateTime.from_unix_local(timestamp);
        return "%d-%d".printf(msg_time.get_year(), msg_time.get_day_of_year());
    }

    private string format_date_separator(int64 timestamp) {
        var now = new GLib.DateTime.now_local();
        var msg_time = new GLib.DateTime.from_unix_local(timestamp);

        if (now.get_year() == msg_time.get_year() && now.get_day_of_year() == msg_time.get_day_of_year()) {
            return "Hoy";
        }

        var yesterday = now.add_days(-1);
        if (yesterday.get_year() == msg_time.get_year() && yesterday.get_day_of_year() == msg_time.get_day_of_year()) {
            return "Ayer";
        }

        return msg_time.format("%d de %B");
    }

    public void add_message(MessageInfo message) {
        // Date separator if new day
        if (message.timestamp > 0) {
            string day_id = get_day_identifier(message.timestamp);
            if (day_id != _last_day_id) {
                _last_day_id = day_id;
                _last_sender_id = "";
                var date_row = new Gtk.ListBoxRow();
                date_row.set_selectable(false);
                date_row.set_activatable(false);
                var date_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 0);
                date_box.set_halign(Gtk.Align.CENTER);
                var date_label = new Gtk.Label(format_date_separator(message.timestamp));
                date_label.add_css_class("date-separator");
                date_box.append(date_label);
                date_row.set_child(date_box);
                message_list.append(date_row);
            }
        }

        var row = new Gtk.ListBoxRow();
        row.set_selectable(false);
        row.set_activatable(false);

        var bubble_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 0);
        bubble_box.set_hexpand(true);

        var message_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 2);
        message_box.set_margin_top(2);
        message_box.set_margin_bottom(2);
        message_box.set_margin_start(8);
        message_box.set_margin_end(8);

        bool is_group_chat = _current_is_group || (message.chat_jid != null && message.chat_jid.has_suffix("@g.us"));
        if (is_group_chat && !message.from_me) {
            string sender_key = (message.sender != null) ? message.sender : "";
            if (sender_key != _last_sender_id || _last_sender_id == "") {
                string display_sender = (message.sender_name != null && message.sender_name != "")
                    ? message.sender_name
                    : format_sender_fallback(sender_key);
                if (display_sender != "") {
                    var sender_label = new Gtk.Label(display_sender);
                    sender_label.set_halign(Gtk.Align.START);
                    sender_label.set_ellipsize(Pango.EllipsizeMode.END);
                    sender_label.set_max_width_chars(32);
                    sender_label.add_css_class("group-sender-label");
                    sender_label.add_css_class(get_sender_color_class(sender_key));
                    message_box.append(sender_label);
                }
                _last_sender_id = sender_key;
            }
        } else if (message.from_me) {
            _last_sender_id = "__me__";
        }

        bool has_media = (message.media_path != null && message.media_path != "");
        bool is_sticker = has_media && (
            (message.media_mime != null && message.media_mime == "image/webp") ||
            message.media_path.has_suffix(".webp")
        );

        if (has_media) {
            var f = GLib.File.new_for_path(message.media_path);
            if (f.query_exists(null)) {
                var media_picture = new Gtk.Picture();
                media_picture.set_content_fit(Gtk.ContentFit.SCALE_DOWN);
                media_picture.set_can_shrink(true);

                if (is_sticker) {
                    var anim_paintable = AnimatedWebpPaintable.try_from_file(message.media_path);
                    if (anim_paintable != null) {
                        media_picture.set_paintable(anim_paintable);
                        media_picture.map.connect(() => {
                            anim_paintable.start();
                        });
                        media_picture.unmap.connect(() => {
                            anim_paintable.stop();
                        });
                        media_picture.destroy.connect(() => {
                            anim_paintable.stop();
                        });
                    } else {
                        media_picture.set_filename(message.media_path);
                    }
                    media_picture.add_css_class("media-picture-sticker");
                    media_picture.set_size_request(160, 160);
                } else {
                    media_picture.set_filename(message.media_path);
                    media_picture.add_css_class("media-picture");
                    media_picture.set_size_request(260, 180);
                }
                message_box.append(media_picture);
            }
        }

        // Text label or Code Snippet block
        if (message.text != null && message.text.strip() != "") {
            string raw_text = message.text;
            if (raw_text.contains("```")) {
                var code_card = new Gtk.Box(Gtk.Orientation.VERTICAL, 4);
                code_card.add_css_class("code-snippet-box");

                var code_header = new Gtk.Label("{ } Código");
                code_header.set_halign(Gtk.Align.START);
                code_header.add_css_class("code-snippet-header");
                code_card.append(code_header);

                string clean_code = raw_text.replace("```", "").strip();
                var code_label = new Gtk.Label(clean_code);
                code_label.set_halign(Gtk.Align.START);
                code_label.set_wrap(true);
                code_label.set_wrap_mode(Pango.WrapMode.WORD_CHAR);
                code_label.set_natural_wrap_mode(Gtk.NaturalWrapMode.NONE);
                code_label.set_selectable(true);
                code_card.append(code_label);
                message_box.append(code_card);
            } else {
                var content_label = new Gtk.Label(raw_text);
                content_label.set_halign(message.from_me ? Gtk.Align.END : Gtk.Align.START);
                content_label.set_wrap(true);
                content_label.set_wrap_mode(Pango.WrapMode.WORD_CHAR);
                content_label.set_natural_wrap_mode(Gtk.NaturalWrapMode.NONE);
                content_label.set_selectable(true);
                if (!is_sticker) {
                    content_label.add_css_class("message-bubble");
                    content_label.add_css_class(message.from_me ? "message-outgoing" : "message-incoming");
                }
                message_box.append(content_label);
            }
        } else if (!has_media) {
            var content_label = new Gtk.Label("");
            content_label.set_halign(message.from_me ? Gtk.Align.END : Gtk.Align.START);
            content_label.add_css_class("message-bubble");
            content_label.add_css_class(message.from_me ? "message-outgoing" : "message-incoming");
            message_box.append(content_label);
        }

        // Timestamp & Read Receipt Checkmarks
        var time_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 2);
        time_box.set_halign(message.from_me ? Gtk.Align.END : Gtk.Align.START);
        time_box.set_margin_top(1);

        var time_label = new Gtk.Label(format_time(message.timestamp));
        time_label.add_css_class("message-time");
        time_label.add_css_class("caption");
        time_label.add_css_class("dim-label");
        time_box.append(time_label);

        if (message.from_me) {
            var check_label = new Gtk.Label("✓✓");
            check_label.add_css_class("receipt-check");
            time_box.append(check_label);
        }

        message_box.append(time_box);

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
        GLib.Idle.add(() => {
            var vadj = messages_scroll.get_vadjustment();
            if (vadj != null) {
                vadj.set_value(vadj.get_upper() - vadj.get_page_size());
            }
            return false;
        });
    }

    public void clear_messages() {
        _last_day_id = "";
        _last_sender_id = "";
        while (message_list.get_first_child() != null) {
            message_list.remove(message_list.get_first_child());
        }
    }

    private string format_sender_fallback(string sender_jid) {
        if (sender_jid == "") return "";
        int at_idx = sender_jid.index_of("@");
        string user_part = at_idx > 0 ? sender_jid.substring(0, at_idx) : sender_jid;
        int colon_idx = user_part.index_of(":");
        if (colon_idx > 0) {
            user_part = user_part.substring(0, colon_idx);
        }
        if (user_part.length >= 10) {
            return "+" + user_part;
        }
        return user_part;
    }

    private string get_sender_color_class(string sender_jid) {
        uint hash = sender_jid.hash();
        return "sender-color-%u".printf(hash % 6);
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

    private string format_time(int64 timestamp) {
        var dt = new GLib.DateTime.from_unix_local(timestamp);
        return dt.format("%H:%M");
    }
}
