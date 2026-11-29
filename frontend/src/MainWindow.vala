using Gtk;
using Json;
using Granite;
using GLib;

/**
 * MainWindow:
 * Main application window with integrated CSD split headerbar,
 * chat list sidebar with category filters, and conversation view.
 * Compliant with elementary OS Granite and GTK4 design system.
 */
public class MainWindow : Gtk.ApplicationWindow {
    private BackendProxy backend;
    private ChatManager chat_manager;
    private Gtk.Stack stack;
    private Gtk.Picture qr_picture;
    private Gtk.Label status_label;
    private Gtk.ListBox chat_list;
    private Gtk.SearchEntry search_entry;
    private string search_query = "";
    private ConversationWindow? conversation_window;
    private Gtk.ScrolledWindow chat_scroll;
    private Gtk.Paned chat_paned;
    private string current_chat_jid = "";
    private int64 unread_total;
    private int64 startup_time = 0;

    // Integrated Titlebar CSD widgets
    private Gtk.Stack titlebar_stack;
    private Gtk.HeaderBar login_header;
    private Gtk.Box chat_titlebar_box;
    private Gtk.HeaderBar left_header;
    private Gtk.HeaderBar right_header;

    // Right header conversation widgets
    private Gtk.Box conv_header_box;
    private AvatarImage conv_header_avatar;
    private Gtk.Label conv_header_name;
    private Gtk.Image conv_verified_badge;
    private Gtk.Label conv_header_status;
    private Gtk.Button conv_search_btn;
    private Gtk.Button conv_info_btn;

    // Sidebar Bottom Navigation Bar & Group Sub-filter Chips
    private string current_filter_category = "contacts";
    private string current_group_subfilter = "all";
    private bool filter_unread_only = false;
    private bool filter_show_all = false;
    private GLib.SimpleAction? show_all_action = null;
    private Gtk.Button nav_contacts;
    private Gtk.Button nav_groups;
    private Gtk.Button nav_channels;
    private Gtk.Box group_chips_box;
    private Gtk.Button group_chip_all;
    private Gtk.Button group_chip_regular;
    private Gtk.Button group_chip_communities;

    public MainWindow (Gtk.Application app) {
        GLib.Object (application: app, title: "Iris", default_width: 1000, default_height: 650);
        set_size_request (640, 480);

        startup_time = GLib.get_real_time() / 1000000;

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
        // =====================================================================
        // 1. INTEGRATED TITLEBAR (CSD)
        // =====================================================================
        titlebar_stack = new Gtk.Stack();
        titlebar_stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE);

        // A. Login HeaderBar
        login_header = new Gtk.HeaderBar();
        login_header.show_title_buttons = true;
        var login_title = new Gtk.Label("Iris");
        login_title.add_css_class("title-3");
        login_title.add_css_class("iris-title");
        login_header.set_title_widget(login_title);
        titlebar_stack.add_named(login_header, "login");

        // B. Chat Split HeaderBar
        chat_titlebar_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 0);
        chat_titlebar_box.add_css_class("split-header-box");

        // Left HeaderBar (Sidebar)
        left_header = new Gtk.HeaderBar();
        left_header.show_title_buttons = true;
        left_header.add_css_class("sidebar-header");
        left_header.set_size_request(320, 48);

        // Blank center widget prevents GTK4 from showing duplicate centered window title
        left_header.set_title_widget(new Gtk.Box(Gtk.Orientation.HORIZONTAL, 0));

        var app_title = new Gtk.Label("Iris");
        app_title.add_css_class("title-3");
        app_title.add_css_class("iris-title");
        app_title.set_margin_start(4);
        app_title.set_margin_end(6);
        left_header.pack_start(app_title);

        var menu_btn = new Gtk.MenuButton();
        menu_btn.set_icon_name("view-more-symbolic");
        menu_btn.add_css_class("flat");
        menu_btn.add_css_class("circular");
        menu_btn.set_valign(Gtk.Align.CENTER);
        menu_btn.set_halign(Gtk.Align.CENTER);
        menu_btn.set_size_request(34, 34);
        menu_btn.set_tooltip_text("Opciones");

        var menu_model = new GLib.Menu();
        menu_model.append("Todos los chats", "win.filter-all");
        menu_model.append("Solo no leídos", "win.filter-unread");
        menu_model.append("Nuevo grupo", "app.new-group");
        menu_model.append("Ajustes", "app.settings");
        menu_model.append("Cerrar sesión", "app.logout");
        menu_btn.set_menu_model(menu_model);
        left_header.pack_end(menu_btn);

        show_all_action = new GLib.SimpleAction.stateful("filter-all", null, new GLib.Variant.boolean(false));
        show_all_action.change_state.connect((state) => {
            if (state != null) {
                bool active = state.get_boolean();
                show_all_action.set_state(state);
                filter_show_all = active;
                if (group_chips_box != null) {
                    group_chips_box.set_visible(!active && current_filter_category == "groups");
                }
                chat_list?.invalidate_filter();
            }
        });
        this.add_action(show_all_action);

        var unread_action = new GLib.SimpleAction.stateful("filter-unread", null, new GLib.Variant.boolean(false));
        unread_action.change_state.connect((state) => {
            if (state != null) {
                bool active = state.get_boolean();
                unread_action.set_state(state);
                filter_unread_only = active;
                chat_list?.invalidate_filter();
            }
        });
        this.add_action(unread_action);

        var new_chat_btn = new Gtk.Button();
        new_chat_btn.set_icon_name("list-add-symbolic");
        new_chat_btn.add_css_class("flat");
        new_chat_btn.add_css_class("circular");
        new_chat_btn.set_valign(Gtk.Align.CENTER);
        new_chat_btn.set_halign(Gtk.Align.CENTER);
        new_chat_btn.set_size_request(34, 34);
        new_chat_btn.set_tooltip_text("Nuevo chat");
        left_header.pack_end(new_chat_btn);

        // Right HeaderBar (Conversation)
        right_header = new Gtk.HeaderBar();
        right_header.show_title_buttons = true;
        right_header.add_css_class("conversation-header");
        right_header.set_hexpand(true);

        // Blank center widget prevents GTK4 from showing duplicate centered window title
        right_header.set_title_widget(new Gtk.Box(Gtk.Orientation.HORIZONTAL, 0));

        // Active conversation header widgets
        conv_header_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 10);
        conv_header_box.set_valign(Gtk.Align.CENTER);
        conv_header_box.set_visible(false);

        conv_header_avatar = new AvatarImage();
        conv_header_avatar.set_size(36);
        conv_header_avatar.add_css_class("circular");
        conv_header_avatar.add_css_class("conversation-avatar");
        conv_header_box.append(conv_header_avatar);

        var conv_meta_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 1);
        conv_meta_box.set_valign(Gtk.Align.CENTER);

        var name_row = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 4);
        conv_header_name = new Gtk.Label("");
        conv_header_name.add_css_class("conv-title-name");
        conv_header_name.set_ellipsize(Pango.EllipsizeMode.END);
        conv_header_name.set_max_width_chars(30);
        conv_header_name.set_halign(Gtk.Align.START);
        name_row.append(conv_header_name);

        conv_verified_badge = new Gtk.Image.from_icon_name("emblem-default-symbolic");
        conv_verified_badge.set_pixel_size(14);
        conv_verified_badge.add_css_class("verified-badge-icon");
        name_row.append(conv_verified_badge);
        conv_meta_box.append(name_row);

        conv_header_status = new Gtk.Label("● en línea");
        conv_header_status.set_halign(Gtk.Align.START);
        conv_header_status.set_ellipsize(Pango.EllipsizeMode.END);
        conv_header_status.set_max_width_chars(30);
        conv_header_status.add_css_class("conv-status-online");
        conv_header_status.add_css_class("caption");
        conv_meta_box.append(conv_header_status);

        conv_header_box.append(conv_meta_box);
        right_header.pack_start(conv_header_box);

        // Action buttons on right side of header
        conv_info_btn = new Gtk.Button();
        conv_info_btn.set_icon_name("dialog-information-symbolic");
        conv_info_btn.add_css_class("flat");
        conv_info_btn.add_css_class("circular");
        conv_info_btn.set_valign(Gtk.Align.CENTER);
        conv_info_btn.set_halign(Gtk.Align.CENTER);
        conv_info_btn.set_size_request(34, 34);
        conv_info_btn.set_tooltip_text("Información del contacto");
        conv_info_btn.set_visible(false);
        right_header.pack_end(conv_info_btn);

        conv_search_btn = new Gtk.Button();
        conv_search_btn.set_icon_name("edit-find-symbolic");
        conv_search_btn.add_css_class("flat");
        conv_search_btn.add_css_class("circular");
        conv_search_btn.set_valign(Gtk.Align.CENTER);
        conv_search_btn.set_halign(Gtk.Align.CENTER);
        conv_search_btn.set_size_request(34, 34);
        conv_search_btn.set_tooltip_text("Buscar en conversación");
        conv_search_btn.set_visible(false);
        right_header.pack_end(conv_search_btn);

        chat_titlebar_box.append(left_header);
        chat_titlebar_box.append(right_header);
        titlebar_stack.add_named(chat_titlebar_box, "chat");

        // Split window decoration buttons to prevent duplicates across split headerbars
        update_headerbar_decorations();

        var settings = Gtk.Settings.get_default();
        if (settings != null) {
            settings.notify["gtk-decoration-layout"].connect(() => {
                update_headerbar_decorations();
            });
        }

        // Set client-side decoration titlebar
        set_titlebar(titlebar_stack);
        titlebar_stack.set_visible_child_name("login");

        // =====================================================================
        // 2. WINDOW CONTENT
        // =====================================================================
        stack = new Gtk.Stack ();
        stack.set_transition_type (Gtk.StackTransitionType.CROSSFADE);

        // Login view
        var login_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 16);
        login_box.set_valign (Gtk.Align.CENTER);
        login_box.set_halign (Gtk.Align.CENTER);
        var title = new Gtk.Label ("Iris");
        title.add_css_class ("title-1");
        status_label = new Gtk.Label ("Escanea el código QR con WhatsApp en tu teléfono");
        status_label.add_css_class ("dim-label");
        qr_picture = new Gtk.Picture ();
        qr_picture.set_size_request (256, 256);
        login_box.append (title);
        login_box.append (status_label);
        login_box.append (qr_picture);
        stack.add_named (login_box, "login");

        // Dual-pane layout (sidebar + conversation)
        chat_paned = new Gtk.Paned(Gtk.Orientation.HORIZONTAL);
        chat_paned.set_wide_handle(true);
        chat_paned.set_resize_start_child(false);
        chat_paned.set_resize_end_child(true);
        chat_paned.set_shrink_start_child(false);
        chat_paned.set_shrink_end_child(true);
        chat_paned.set_position(320);

        // Keep left headerbar synchronized with paned divider position
        chat_paned.notify["position"].connect(() => {
            int pos = chat_paned.get_position();
            if (pos >= 240) {
                left_header.set_size_request(pos, 48);
            }
        });

        chat_paned.realize.connect(() => {
            int pos = chat_paned.get_position();
            if (pos >= 240) {
                left_header.set_size_request(pos, 48);
            }
        });

        // Sidebar
        var sidebar = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        sidebar.set_size_request (260, -1);
        sidebar.add_css_class ("sidebar");
        sidebar.add_css_class ("chat-sidebar");

        // Search entry
        search_entry = new Gtk.SearchEntry();
        search_entry.set_placeholder_text("Buscar chats...");
        search_entry.add_css_class("chat-search");
        search_entry.search_changed.connect(on_search_changed);
        search_entry.stop_search.connect(() => {
            search_entry.set_text("");
        });
        sidebar.append(search_entry);

        // Group sub-filter chips (visible only in Groups tab)
        sidebar.append(build_group_chips());

        // Chat list scroll area
        chat_scroll = new Gtk.ScrolledWindow ();
        chat_scroll.set_vexpand(true);
        chat_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);

        chat_list = new Gtk.ListBox ();
        chat_list.set_selection_mode (Gtk.SelectionMode.SINGLE);
        chat_list.set_activate_on_single_click(true);
        chat_list.row_activated.connect (on_chat_activated);
        chat_list.set_filter_func(filter_chat_row);
        chat_list.set_sort_func(sort_chat_rows);
        chat_list.add_css_class("chat-list");

        var empty_search_label = new Gtk.Label("No se encontraron chats");
        empty_search_label.add_css_class("dim-label");
        empty_search_label.set_margin_top(24);
        empty_search_label.set_margin_bottom(24);
        chat_list.set_placeholder(empty_search_label);

        chat_scroll.set_child (chat_list);
        sidebar.append (chat_scroll);

        // Bottom Navigation Bar
        sidebar.append(build_bottom_nav_bar());

        chat_paned.set_start_child(sidebar);
        sidebar.set_vexpand(true);

        // Conversation placeholder
        var placeholder = build_conversation_placeholder();
        chat_paned.set_end_child(placeholder);

        stack.add_named(chat_paned, "chat");

        set_child(stack);
        stack.set_visible_child_name("login");
    }

    private void update_headerbar_decorations() {
        var settings = Gtk.Settings.get_default();
        string layout = "close:minimize";
        if (settings != null && settings.gtk_decoration_layout != null) {
            layout = settings.gtk_decoration_layout;
        }

        string[] parts = layout.split(":", 2);
        string left_part = parts[0];
        string right_part = (parts.length > 1) ? parts[1] : "";

        // Left headerbar receives only leading controls (e.g. close)
        left_header.decoration_layout = left_part + ":";
        // Right headerbar receives only trailing controls (e.g. minimize, maximize)
        right_header.decoration_layout = ":" + right_part;
    }

    private Gtk.Box build_conversation_placeholder() {
        var box = new Gtk.Box(Gtk.Orientation.VERTICAL, 14);
        box.set_valign(Gtk.Align.CENTER);
        box.set_halign(Gtk.Align.CENTER);
        box.set_vexpand(true);
        box.set_hexpand(true);
        box.add_css_class("conversation-placeholder");

        var icon = new Gtk.Image.from_icon_name("chat-message-new-symbolic");
        icon.set_pixel_size(72);
        icon.add_css_class("placeholder-icon");
        box.append(icon);

        var desc = new Gtk.Label("Selecciona un chat para empezar a conversar");
        desc.add_css_class("dim-label");
        desc.add_css_class("title-4");
        box.append(desc);

        return box;
    }

    private Gtk.Button create_nav_item(string icon_name, string label_text, string category) {
        var btn = new Gtk.Button();
        btn.add_css_class("flat");
        btn.add_css_class("nav-bar-item");
        btn.set_hexpand(true);

        var content = new Gtk.Box(Gtk.Orientation.VERTICAL, 2);
        content.set_halign(Gtk.Align.CENTER);
        content.set_valign(Gtk.Align.CENTER);

        var icon = new Gtk.Image.from_icon_name(icon_name);
        icon.set_pixel_size(18);
        content.append(icon);

        var label = new Gtk.Label(label_text);
        label.add_css_class("nav-bar-label");
        label.set_ellipsize(Pango.EllipsizeMode.END);
        content.append(label);

        btn.set_child(content);
        btn.clicked.connect(() => set_filter_category(category));
        return btn;
    }

    private Gtk.Box build_group_chips() {
        group_chips_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 6);
        group_chips_box.add_css_class("group-chips-box");
        group_chips_box.set_visible(false);

        group_chip_all = new Gtk.Button.with_label("Todos");
        group_chip_all.add_css_class("group-chip");
        group_chip_all.add_css_class("active");
        group_chip_all.clicked.connect(() => set_group_subfilter("all"));
        group_chips_box.append(group_chip_all);

        group_chip_regular = new Gtk.Button.with_label("Grupos");
        group_chip_regular.add_css_class("group-chip");
        group_chip_regular.clicked.connect(() => set_group_subfilter("regular"));
        group_chips_box.append(group_chip_regular);

        group_chip_communities = new Gtk.Button.with_label("Comunidades");
        group_chip_communities.add_css_class("group-chip");
        group_chip_communities.clicked.connect(() => set_group_subfilter("communities"));
        group_chips_box.append(group_chip_communities);

        return group_chips_box;
    }

    private void set_group_subfilter(string subfilter) {
        current_group_subfilter = subfilter;
        group_chip_all.remove_css_class("active");
        group_chip_regular.remove_css_class("active");
        group_chip_communities.remove_css_class("active");

        if (subfilter == "all") group_chip_all.add_css_class("active");
        else if (subfilter == "regular") group_chip_regular.add_css_class("active");
        else if (subfilter == "communities") group_chip_communities.add_css_class("active");

        chat_list.invalidate_filter();
    }

    private Gtk.Box build_bottom_nav_bar() {
        var box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 4);
        box.set_homogeneous(true);
        box.add_css_class("bottom-nav-bar");

        nav_contacts = create_nav_item("avatar-default-symbolic", "Contactos", "contacts");
        nav_contacts.add_css_class("active");
        box.append(nav_contacts);

        nav_groups = create_nav_item("system-users-symbolic", "Grupos", "groups");
        box.append(nav_groups);

        nav_channels = create_nav_item("emblem-shared-symbolic", "Canales", "channels");
        box.append(nav_channels);

        return box;
    }

    private void set_filter_category(string category) {
        current_filter_category = category;
        if (filter_show_all && show_all_action != null) {
            filter_show_all = false;
            show_all_action.set_state(new GLib.Variant.boolean(false));
        }

        nav_contacts.remove_css_class("active");
        nav_groups.remove_css_class("active");
        nav_channels.remove_css_class("active");

        if (category == "contacts") nav_contacts.add_css_class("active");
        else if (category == "groups") nav_groups.add_css_class("active");
        else if (category == "channels") nav_channels.add_css_class("active");

        if (group_chips_box != null) {
            group_chips_box.set_visible(category == "groups");
        }

        chat_list.invalidate_filter();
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
            titlebar_stack.set_visible_child_name("chat");
            chat_manager.load_chats.begin();
        } else {
            stack.set_visible_child_name("login");
            titlebar_stack.set_visible_child_name("login");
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
        status_label.set_label("Sincronizando historial... " + payload + "%");
    }

    private void on_chats_loaded(GLib.List<ChatInfo?> chats) {
        while (chat_list.get_first_child() != null) {
            chat_list.remove(chat_list.get_first_child());
        }

        foreach (var chat in chats) {
            var row = new ChatListRow();
            row.bind_chat(chat);
            chat_manager.register_chat_row(row);
            chat_list.append(row);
        }

        update_unread_total();
        chat_list.invalidate_filter();
        chat_list.invalidate_sort();
    }

    private int sort_chat_rows(Gtk.ListBoxRow row1, Gtk.ListBoxRow row2) {
        var chat1 = row1 as ChatListRow;
        var chat2 = row2 as ChatListRow;
        if (chat1 == null || chat2 == null) return 0;
        int64 ts1 = chat1.get_chat_info().last_ts;
        int64 ts2 = chat2.get_chat_info().last_ts;
        if (ts1 > ts2) return -1;
        if (ts1 < ts2) return 1;
        return 0;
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
        var chat_row = row as ChatListRow;
        if (chat_row == null) {
            return true;
        }

        var info = chat_row.get_chat_info();

        // 1. Unread filter from top menu
        if (filter_unread_only && info.unread <= 0) {
            return false;
        }

        // 2. Bottom navigation category filter (skipped if "Todos los chats" is active in menu)
        if (!filter_show_all) {
            bool is_channel = (info.jid != null && (info.jid.contains("@newsletter") || info.jid.contains("@broadcast")));
            if (current_filter_category == "contacts") {
                if (info.is_group || is_channel) {
                    return false;
                }
            } else if (current_filter_category == "groups") {
                if (!info.is_group) {
                    return false;
                }
                bool is_community = info.is_parent || (info.linked_parent_jid != null && info.linked_parent_jid != "");
                if (current_group_subfilter == "regular" && is_community) {
                    return false;
                }
                if (current_group_subfilter == "communities" && !is_community) {
                    return false;
                }
            } else if (current_filter_category == "channels") {
                if (!is_channel) {
                    return false;
                }
            }
        }

        // 2. Search query filter
        if (search_query == null || search_query == "") {
            return true;
        }

        // Standard text match (Name, JID, or last message)
        if (info.name != null && info.name != "" && info.name.casefold().contains(search_query)) {
            return true;
        }
        if (info.jid != null && info.jid != "" && info.jid.casefold().contains(search_query)) {
            return true;
        }
        if (info.last_msg_text != null && info.last_msg_text != "" && info.last_msg_text.casefold().contains(search_query)) {
            return true;
        }

        // Phone digits match
        string query_digits = extract_digits(search_query);
        if (query_digits.length >= 3) {
            if (info.jid != null && info.jid != "") {
                int at_idx = info.jid.index_of("@");
                string jid_num = at_idx > 0 ? info.jid.substring(0, at_idx) : info.jid;
                string jid_digits = extract_digits(jid_num);
                if (jid_digits.contains(query_digits)) {
                    return true;
                }
            }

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
        update_unread_total();
    }

    private void on_chat_manager_message_received(MessageInfo message) {
        chat_list.invalidate_sort();

        if (message.chat_jid == current_chat_jid && conversation_window != null) {
            conversation_window.add_message(message);
            try {
                backend.mark_read(message.chat_jid, new string[] { message.id });
            } catch (Error e) {
                // Ignore
            }
        } else {
            if (!message.from_me) {
                unread_total++;
                update_badge();

                bool is_fresh = (message.timestamp >= startup_time - 30);
                if (is_fresh) {
                    show_notification("Nuevo mensaje", message.text == "" ? message.chat_jid : message.text);
                    var toast = new Granite.Toast(message.text == "" ? "Nuevo mensaje" : message.text);
                    toast.send_notification();
                }
            }
        }
    }

    private void on_avatar_downloaded(string jid, string avatar_path) {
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

        try {
            backend.mark_read(jid, new string[0]);
        } catch (Error e) {
            stderr.printf("mark_read: %s\n", e.message);
        }

        if (chat_manager.get_chat(jid) != null) {
            var chat = chat_manager.get_chat(jid);
            chat_manager.update_unread(jid, 0);
            unread_total = int64.max(0, unread_total - (chat != null ? chat.unread : 0));
            update_badge();
        }
    }

    private void open_conversation(string jid) {
        ChatInfo? chat_info = chat_manager.get_chat(jid);
        if (chat_info == null) {
            stderr.printf("Chat info not found for %s\n", jid);
            return;
        }

        update_header_for_chat((ChatInfo)chat_info);

        if (conversation_window == null) {
            conversation_window = new ConversationWindow(backend);
            conversation_window.message_sent.connect(on_conversation_message_sent);
            conversation_window.chat_closed.connect(on_conversation_closed);

            if (chat_paned != null) {
                chat_paned.set_end_child(conversation_window);
                conversation_window.set_hexpand(true);
                conversation_window.set_vexpand(true);
            }
        }

        conversation_window.update_header((ChatInfo)chat_info);
        conversation_window.clear_messages();

        load_messages_async(jid);
    }

    private void update_header_for_chat(ChatInfo chat_info) {
        string display_name = chat_info.name;
        if (display_name == "" || display_name == chat_info.jid) {
            display_name = format_jid_for_display(chat_info.jid);
        }
        conv_header_name.set_label(display_name);

        if (chat_info.avatar_path != null && chat_info.avatar_path != "") {
            conv_header_avatar.set_from_file(chat_info.avatar_path);
        } else {
            conv_header_avatar.set_from_name(display_name);
            conv_header_avatar.set_contact_jid(chat_info.jid);
        }

        if (chat_info.is_group) {
            conv_header_status.set_label("Grupo");
            conv_verified_badge.set_visible(false);
        } else if (chat_info.presence != null && chat_info.presence != "") {
            conv_header_status.set_label("● " + chat_info.presence);
            conv_verified_badge.set_visible(true);
        } else {
            conv_header_status.set_label("● en línea");
            conv_verified_badge.set_visible(true);
        }

        conv_header_box.set_visible(true);
        conv_search_btn.set_visible(true);
        conv_info_btn.set_visible(true);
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
                    msg.sender_name = obj.has_member("sender_name") ? obj.get_string_member("sender_name") : "";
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
        conv_header_box.set_visible(false);
        conv_search_btn.set_visible(false);
        conv_info_btn.set_visible(false);

        if (conversation_window != null) {
            if (chat_paned != null) {
                chat_paned.set_end_child(build_conversation_placeholder());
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
    public bool is_parent;
    public string linked_parent_jid;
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
    public string sender_name;
    public int64 timestamp;
    public string text;
    public string media_path;
    public string media_mime;
    public bool from_me;
}
