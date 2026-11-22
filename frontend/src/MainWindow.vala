using Gtk;
using Json;
using Granite;
using GLib;

/**
 * MainWindow:
 * Main application window with chat list sidebar and conversation view.
 * Uses ChatManager for backend communication and state management.
 */
public class MainWindow : Gtk.ApplicationWindow {
    private BackendProxy backend;
    private ChatManager chat_manager;
    private Gtk.Stack stack;
    private Gtk.Picture qr_picture;
    private Gtk.Label status_label;
    private Gtk.ListBox chat_list;
    private Gtk.SearchEntry search_entry;
    private string search_query;
    private ConversationWindow? conversation_window;
    private Gtk.ScrolledWindow chat_scroll;
    private Gtk.Paned chat_paned;
    private string current_chat_jid;
    private int64 unread_total;

    public MainWindow (Gtk.Application app) {
        GLib.Object (application: app, title: "Iris", default_width: 900, default_height: 600);

        backend = new BackendProxy ();
        chat_manager = new ChatManager(backend);

        build_ui();
        connect_chat_manager_signals();

        backend.state_changed.connect (on_state_changed);
        backend.qr_code.connect (on_qr_code);
        backend.error_occurred.connect (on_error);
        backend.history_sync_progress.connect (on_history_progress);

        // Initial state check
        GLib.Idle.add (() => {
            try {
                string s = backend.get_state ();
                on_state_changed (s);
            } catch (Error e) {
                stderr.printf ("get_state: %s\n", e.message);
            }
            try {
                backend.login ();
            } catch (Error e) {
                stderr.printf ("login: %s\n", e.message);
            }
            return false;
        });
    }

    private void build_ui () {
        stack = new Gtk.Stack ();
        stack.set_transition_type (Gtk.StackTransitionType.CROSSFADE);

        // Login view
        var login_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 12);
        login_box.set_valign (Gtk.Align.CENTER);
        login_box.set_halign (Gtk.Align.CENTER);
        var title = new Gtk.Label ("Iris - WhatsApp");
        title.add_css_class ("title-1");
        status_label = new Gtk.Label ("Escanea el código QR con tu teléfono");
        qr_picture = new Gtk.Picture ();
        qr_picture.set_size_request (256, 256);
        login_box.append (title);
        login_box.append (status_label);
        login_box.append (qr_picture);
        stack.add_named (login_box, "login");

        // Chat view (sidebar + conversation) - using Paned for resizable sidebar
        chat_paned = new Gtk.Paned(Gtk.Orientation.HORIZONTAL);
        chat_paned.set_wide_handle(true);

        // Sidebar with chat list
        var sidebar = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        sidebar.set_size_request (320, -1);
        sidebar.add_css_class ("sidebar");
        sidebar.add_css_class ("chat-sidebar");

        var sidebar_header = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
        sidebar_header.set_margin_top (12);
        sidebar_header.set_margin_bottom (6);
        sidebar_header.set_margin_start (12);
        sidebar_header.set_margin_end (12);

        var sidebar_title = new Gtk.Label ("Chats");
        sidebar_title.add_css_class ("title-4");
        sidebar_title.set_hexpand(true);
        sidebar_header.append (sidebar_title);

        var new_chat_btn = new Gtk.Button();
        new_chat_btn.set_icon_name("list-add-symbolic");
        new_chat_btn.add_css_class("flat");
        new_chat_btn.set_tooltip_text("Nuevo chat");
        sidebar_header.append(new_chat_btn);

        sidebar.append(sidebar_header);

        // Search entry for chats
        search_entry = new Gtk.SearchEntry();
        search_entry.set_placeholder_text("Buscar chats...");
        search_entry.set_margin_start(12);
        search_entry.set_margin_end(12);
        search_entry.set_margin_bottom(6);
        search_entry.add_css_class("chat-search");
        search_entry.search_changed.connect(on_search_changed);
        search_entry.stop_search.connect(() => {
            search_entry.set_text("");
        });
        sidebar.append(search_entry);

        chat_scroll = new Gtk.ScrolledWindow ();
        chat_scroll.set_vexpand(true);
        chat_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);
        chat_scroll.add_css_class("chat-list-scroll");

        chat_list = new Gtk.ListBox ();
        chat_list.set_selection_mode (Gtk.SelectionMode.SINGLE);
        chat_list.set_activate_on_single_click(true);
        chat_list.row_activated.connect (on_chat_activated);
        chat_list.set_filter_func(filter_chat_row);
        chat_list.add_css_class("chat-list");

        var empty_search_label = new Gtk.Label("No se encontraron chats");
        empty_search_label.add_css_class("dim-label");
        empty_search_label.set_margin_top(24);
        empty_search_label.set_margin_bottom(24);
        chat_list.set_placeholder(empty_search_label);

        chat_scroll.set_child (chat_list);
        sidebar.append (chat_scroll);

        // Add sidebar as start child of paned
        chat_paned.set_start_child(sidebar);
        // Set sidebar to not shrink below its minimum size
        sidebar.set_vexpand(true);

        // Conversation view (initially empty placeholder)
        var conversation_placeholder = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);
        conversation_placeholder.set_hexpand(true);
        conversation_placeholder.set_vexpand(true);

        var placeholder_label = new Gtk.Label("Selecciona un chat para empezar");
        placeholder_label.add_css_class("title-3");
        placeholder_label.add_css_class("dim-label");
        placeholder_label.set_valign(Gtk.Align.CENTER);
        placeholder_label.set_halign(Gtk.Align.CENTER);
        placeholder_label.set_vexpand(true);
        placeholder_label.set_hexpand(true);
        conversation_placeholder.append(placeholder_label);

        // Add conversation placeholder as end child of paned
        chat_paned.set_end_child(conversation_placeholder);
        conversation_placeholder.set_hexpand(true);
        conversation_placeholder.set_vexpand(true);

        stack.add_named(chat_paned, "chat");

        set_child(stack);
        stack.set_visible_child_name("login");
    }

    private void connect_chat_manager_signals() {
        chat_manager.chats_loaded.connect(on_chats_loaded);
        chat_manager.chat_updated.connect(on_chat_manager_chat_updated);
        chat_manager.message_received.connect(on_chat_manager_message_received);
        chat_manager.avatar_downloaded.connect(on_avatar_downloaded);
        chat_manager.error_occurred.connect(on_chat_manager_error);
        chat_manager.loading_changed.connect(on_loading_changed);
    }

    private void on_state_changed(string payload) {
        if (payload.contains("\"loggedIn\":true") || payload.contains("\"loggedIn\": true")) {
            stack.set_visible_child_name("chat");
            chat_manager.load_chats.begin();
        } else {
            stack.set_visible_child_name("login");
            clear_conversation();
        }
    }

    private void on_qr_code(string path) {
        try {
            var file = GLib.File.new_for_path(path);
            qr_picture.set_file(file);
            status_label.set_label("Escanea el código QR con tu teléfono");
        } catch (Error e) {
            stderr.printf("qr: %s\n", e.message);
        }
    }

    private void on_error(string message) {
        status_label.set_label("Error: " + message);
    }

    private void on_history_progress(string payload) {
        // Could show progress in status label
        status_label.set_label("Sincronizando historial... " + payload + "%");
    }

    private void on_chats_loaded(GLib.List<ChatInfo?> chats) {
        // Clear existing chat list
        while (chat_list.get_first_child() != null) {
            chat_list.remove(chat_list.get_first_child());
        }

        // Add chat rows
        foreach (var chat in chats) {
            var row = new ChatListRow();
            row.bind_chat(chat);
            chat_manager.register_chat_row(row);
            chat_list.append(row);
        }

        // Update unread total
        update_unread_total();
        chat_list.invalidate_filter();
    }

    private void on_search_changed() {
        search_query = search_entry.get_text().strip().casefold();
        chat_list.invalidate_filter();
    }

    private string extract_digits(string? text) {
        if (text == null || text == "") {
            return "";
        }
        var sb = new StringBuilder();
        for (int i = 0; i < text.length; i++) {
            char c = text[i];
            if (c >= '0' && c <= '9') {
                sb.append_c(c);
            }
        }
        return sb.str;
    }

    private bool filter_chat_row(Gtk.ListBoxRow row) {
        if (search_query == "") {
            return true;
        }

        var chat_row = row as ChatListRow;
        if (chat_row == null) {
            return true;
        }

        var info = chat_row.get_chat_info();

        // 1. Coincidencia por texto estándar (Nombre, JID o último mensaje)
        if (info.name != null && info.name != "" && info.name.casefold().contains(search_query)) {
            return true;
        }
        if (info.jid != null && info.jid != "" && info.jid.casefold().contains(search_query)) {
            return true;
        }
        if (info.last_msg_text != null && info.last_msg_text != "" && info.last_msg_text.casefold().contains(search_query)) {
            return true;
        }

        // 2. Coincidencia por número telefónico (ignora '+', espacios, guiones, paréntesis)
        string query_digits = extract_digits(search_query);
        if (query_digits.length >= 3) {
            // Extraer dígitos de la parte del teléfono del JID
            if (info.jid != null && info.jid != "") {
                int at_idx = info.jid.index_of("@");
                string jid_num = at_idx > 0 ? info.jid.substring(0, at_idx) : info.jid;
                string jid_digits = extract_digits(jid_num);
                if (jid_digits.contains(query_digits)) {
                    return true;
                }
            }

            // También comparar con dígitos en el nombre del contacto
            if (info.name != null && info.name != "") {
                string name_digits = extract_digits(info.name);
                if (name_digits.contains(query_digits)) {
                    return true;
                }
            }
        }

        return false;
    }

    private void on_chat_manager_chat_updated(ChatInfo chat) {
        // Chat info updated, row will be updated via ChatListRow.bind_chat
        update_unread_total();
    }

    private void on_chat_manager_message_received(MessageInfo message) {
        if (message.chat_jid == current_chat_jid && conversation_window != null) {
            conversation_window.add_message(message);
        } else {
            unread_total++;
            update_badge();
            show_notification("Nuevo mensaje", message.text == "" ? message.chat_jid : message.text);
        }

        // In-app toast
        var toast = new Granite.Toast(message.text == "" ? "Nuevo mensaje" : message.text);
        toast.send_notification();
    }

    private void on_avatar_downloaded(string jid, string avatar_path) {
        // Avatar downloaded, row already updated via ChatManager
        stderr.printf("Avatar downloaded for %s: %s\n", jid, avatar_path);
    }

    private void on_chat_manager_error(string message) {
        stderr.printf("ChatManager error: %s\n", message);
        status_label.set_label("Error: " + message);
    }

    private void on_loading_changed(bool loading) {
        if (!loading) {
            status_label.set_label("");
        }
    }

    private void on_chat_activated(Gtk.ListBox box, Gtk.ListBoxRow row) {
        string jid = row.get_name();
        if (jid == "") return;

        current_chat_jid = jid;
        open_conversation(jid);

        // Mark as read
        try {
            backend.mark_read(jid, new string[0]);
        } catch (Error e) {
            stderr.printf("mark_read: %s\n", e.message);
        }

        // Update unread count for this chat
        if (chat_manager.get_chat(jid) != null) {
            var chat = chat_manager.get_chat(jid);
            chat_manager.update_unread(jid, 0);
            unread_total = int64.max(0, unread_total - (chat != null ? chat.unread : 0));
            update_badge();
        }
    }

    private void open_conversation(string jid) {
        // Get chat info
        ChatInfo? chat_info = chat_manager.get_chat(jid);
        if (chat_info == null) {
            stderr.printf("Chat info not found for %s\n", jid);
            return;
        }

        // Create conversation window if not exists
        if (conversation_window == null) {
            conversation_window = new ConversationWindow(backend);
            conversation_window.message_sent.connect(on_conversation_message_sent);
            conversation_window.chat_closed.connect(on_conversation_closed);

            // Replace placeholder with conversation window in paned
            if (chat_paned != null) {
                chat_paned.set_end_child(conversation_window);
                conversation_window.set_hexpand(true);
                conversation_window.set_vexpand(true);
            }
        }

        // Update header with chat info
        conversation_window.update_header((ChatInfo)chat_info);
        conversation_window.clear_messages();

        // Load messages
        load_messages_async(jid);
    }

    private async void load_messages_async(string chat_jid) {
        try {
            string json = "";
            SourceFunc resume = load_messages_async.callback;
            new Thread<void*> ("get-messages", () => {
                try {
                    json = backend.get_messages(chat_jid, 50, "");
                } catch (Error e) {
                    stderr.printf("get_messages error: %s\n", e.message);
                }
                Idle.add((owned) resume);
                return null;
            });
            yield;

            if (json == "") return;

            var parser = new Json.Parser();
            parser.load_from_data(json);
            var root = parser.get_root();

            if (root != null && root.get_node_type() == Json.NodeType.ARRAY) {
                var arr = root.get_array();
                foreach (var node in arr.get_elements()) {
                    var obj = node.get_object();
                    MessageInfo msg = MessageInfo();
                    msg.id = obj.has_member("id") ? obj.get_string_member("id") : "";
                    msg.chat_jid = obj.has_member("chat_jid") ? obj.get_string_member("chat_jid") : "";
                    msg.sender = obj.has_member("sender") ? obj.get_string_member("sender") : "";
                    msg.timestamp = obj.has_member("timestamp") ? obj.get_int_member("timestamp") : 0;
                    msg.text = obj.has_member("text") ? obj.get_string_member("text") : "";
                    msg.media_path = obj.has_member("media_path") ? obj.get_string_member("media_path") : "";
                    msg.media_mime = obj.has_member("media_mime") ? obj.get_string_member("media_mime") : "";
                    msg.from_me = obj.has_member("is_from_me") ? obj.get_boolean_member("is_from_me") : false;

                    conversation_window?.add_message(msg);
                }
            }
        } catch (Error e) {
            stderr.printf("load_messages: %s\n", e.message);
        }
    }

    private void on_conversation_message_sent(string jid, string text) {
        try {
            backend.send_message(jid, text, "");
        } catch (Error e) {
            stderr.printf("send_message: %s\n", e.message);
        }
    }

    private void on_conversation_closed() {
        clear_conversation();
        current_chat_jid = "";
    }

    private void clear_conversation() {
        if (conversation_window != null) {
            if (chat_paned != null) {
                // Restore placeholder
                var conversation_placeholder = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);
                conversation_placeholder.set_hexpand(true);
                conversation_placeholder.set_vexpand(true);

                var placeholder_label = new Gtk.Label("Selecciona un chat para empezar");
                placeholder_label.add_css_class("title-3");
                placeholder_label.add_css_class("dim-label");
                placeholder_label.set_valign(Gtk.Align.CENTER);
                placeholder_label.set_halign(Gtk.Align.CENTER);
                placeholder_label.set_vexpand(true);
                placeholder_label.set_hexpand(true);
                conversation_placeholder.append(placeholder_label);

                chat_paned.set_end_child(conversation_placeholder);
            }
            conversation_window = null;
        }
    }

    private void show_notification(string title, string body) {
        try {
            var notif = new GLib.Notification(title);
            notif.set_body(body);
            this.application.send_notification("com.valawhatsapp", notif);
        } catch (Error e) {
            stderr.printf("notify: %s\n", e.message);
        }
    }

    public void actualizar_badge(int64 unread_count) {
        unread_total = unread_count;
        Granite.Services.Application.set_badge.begin(unread_count);
        Granite.Services.Application.set_badge_visible.begin(unread_count > 0);
    }

    private void update_badge() {
        actualizar_badge(unread_total);
    }

    private void update_unread_total() {
        int64 total = 0;
        var chats = chat_manager.get_all_chats();
        foreach (var chat in chats) {
            total += chat.unread;
        }
        actualizar_badge(total);
    }
}

/**
 * ChatInfo:
 * Data structure for chat information.
 */
public struct ChatInfo {
    public string jid;
    public string name;
    public string avatar_path;
    public int64 last_ts;
    public int unread;
    public bool is_group;
    public string last_msg_text;
    public string presence;
}

/**
 * MessageInfo:
 * Data structure for message information.
 */
public struct MessageInfo {
    public string id;
    public string chat_jid;
    public string sender;
    public int64 timestamp;
    public string text;
    public string media_path;
    public string media_mime;
    public bool from_me;
}