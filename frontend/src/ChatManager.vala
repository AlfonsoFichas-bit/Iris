using GLib;
using Json;
using Gtk;

/**
 * ChatManager:
 * Manages chat list, avatar downloads, and communication with backend.
 * Handles signals for chat updates, message received, and avatar downloads.
 */
public class ChatManager : GLib.Object {
    private BackendProxy backend;
    private GLib.HashTable<string, ChatInfo?> chats_cache;
    private GLib.HashTable<string, GLib.List<ChatListRow>> chat_rows;
    private bool is_loading = false;
    private bool avatar_worker_running = false;
    private GLib.Queue<string> avatar_queue;
    private uint reload_timeout_id = 0;

    public signal void chats_loaded(GLib.List<ChatInfo?> chats);
    public signal void chat_updated(ChatInfo chat);
    public signal void message_received(MessageInfo message);
    public signal void avatar_downloaded(string jid, string avatar_path);
    public signal void error_occurred(string message);
    public signal void loading_changed(bool loading);

    public ChatManager(BackendProxy backend) {
        this.backend = backend;
        chats_cache = new GLib.HashTable<string, ChatInfo?>(GLib.str_hash, GLib.str_equal);
        chat_rows = new GLib.HashTable<string, GLib.List<ChatListRow>>(GLib.str_hash, GLib.str_equal);
        avatar_queue = new GLib.Queue<string>();

        connect_signals();
    }

    private void connect_signals() {
        backend.message_received.connect(on_message_received);
        backend.chat_updated.connect(on_chat_updated);
        backend.state_changed.connect(on_state_changed);
    }

    public async void load_chats() {
        if (is_loading) return;
        
        is_loading = true;
        loading_changed(true);

        try {
            string json = "";
            SourceFunc resume = load_chats.callback;
            new Thread<void*> ("get-chats", () => {
                try {
                    json = backend.get_chats();
                } catch (Error e) {
                    stderr.printf("get_chats thread error: %s\n", e.message);
                }
                Idle.add((owned) resume);
                return null;
            });
            yield;

            if (json == "" || json == "[]") {
                chats_loaded(new GLib.List<ChatInfo?>());
                return;
            }

            var parser = new Json.Parser();
            parser.load_from_data(json);
            var root = parser.get_root();

            if (root != null && root.get_node_type() == Json.NodeType.ARRAY) {
                var arr = root.get_array();
                var chats_list = new GLib.List<ChatInfo?>();

                foreach (var node in arr.get_elements()) {
                    var obj = node.get_object();
                    var chat = parse_chat_info(obj);
                    if (chat.jid != "") {
                        chats_cache[chat.jid] = chat;
                        chats_list.append(chat);
                    }
                }

                chats_loaded(chats_list);
                queue_avatar_downloads(chats_list);
            }
        } catch (Error e) {
            error_occurred("Failed to load chats: %s".printf(e.message));
        } finally {
            is_loading = false;
            loading_changed(false);
        }
    }

    private void queue_avatar_downloads(GLib.List<ChatInfo?> chats) {
        int queued = 0;
        foreach (var chat in chats) {
            if (chat != null && (chat.avatar_path == null || chat.avatar_path == "") && chat.jid != "") {
                avatar_queue.push_tail(chat.jid);
                queued++;
                if (queued >= 50) break; // Priorizar los 50 chats más recientes
            }
        }
        process_next_avatar();
    }

    private void process_next_avatar() {
        if (avatar_worker_running || avatar_queue.is_empty()) return;
        avatar_worker_running = true;

        string jid = avatar_queue.pop_head();
        download_avatar_async.begin(jid, (obj, res) => {
            avatar_worker_running = false;
            GLib.Timeout.add(50, () => {
                process_next_avatar();
                return false;
            });
        });
    }

    private ChatInfo parse_chat_info(Json.Object obj) {
        ChatInfo chat = ChatInfo();
        chat.jid = obj.get_string_member("jid");
        chat.name = obj.has_member("name") ? obj.get_string_member("name") : "";
        chat.avatar_path = obj.has_member("avatar_path") ? obj.get_string_member("avatar_path") : "";
        chat.last_ts = obj.has_member("last_ts") ? obj.get_int_member("last_ts") : 0;
        chat.unread = obj.has_member("unread") ? (int)obj.get_int_member("unread") : 0;
        chat.is_group = obj.has_member("is_group") ? obj.get_boolean_member("is_group") : false;
        chat.is_parent = obj.has_member("is_parent") ? obj.get_boolean_member("is_parent") : false;
        chat.linked_parent_jid = obj.has_member("linked_parent_jid") ? obj.get_string_member("linked_parent_jid") : "";
        chat.last_msg_text = obj.has_member("last_msg_text") ? obj.get_string_member("last_msg_text") : "";
        chat.presence = obj.has_member("presence") ? obj.get_string_member("presence") : "";
        return chat;
    }

    public void register_chat_row(ChatListRow row) {
        string jid = row.get_chat_jid();
        if (jid == null || jid == "") return;
        if (!chat_rows.contains(jid)) {
            chat_rows[jid] = new GLib.List<ChatListRow>();
        }
        chat_rows[jid].append(row);
    }

    public void unregister_chat_row(ChatListRow row) {
        string jid = row.get_chat_jid();
        if (jid == null || jid == "") return;
        if (chat_rows.contains(jid)) {
            chat_rows[jid].remove(row);
            if (chat_rows[jid].length() == 0) {
                chat_rows.remove(jid);
            }
        }
    }

    public async void download_avatar_async(string jid) {
        try {
            string json = "";
            SourceFunc resume = download_avatar_async.callback;
            new Thread<void*> ("get-avatar", () => {
                try {
                    json = backend.get_profile_picture(jid);
                } catch (Error e) {
                    // Ignorar error de timeout silenciosamente en background
                }
                Idle.add((owned) resume);
                return null;
            });
            yield;

            if (json == "") return;

            var parser = new Json.Parser();
            parser.load_from_data(json);
            var root = parser.get_root();
            if (root == null || root.get_node_type() != Json.NodeType.OBJECT) return;
            var obj = root.get_object();

            string avatar_path = obj.has_member("avatar_path") ? obj.get_string_member("avatar_path") : "";
            string error = obj.has_member("error") ? obj.get_string_member("error") : "";

            if (avatar_path != "") {
                // Update cache
                if (chats_cache.contains(jid)) {
                    var chat = chats_cache[jid];
                    chat.avatar_path = avatar_path;
                    chats_cache[jid] = chat;
                }

                // Update all rows for this chat
                if (chat_rows.contains(jid)) {
                    foreach (var row in chat_rows[jid]) {
                        row.update_avatar(avatar_path);
                    }
                }

                avatar_downloaded(jid, avatar_path);
            }
        } catch (Error e) {
            stderr.printf("ChatManager: avatar download error for %s: %s\n", jid, e.message);
        }
    }

    public void trigger_avatar_downloads() {
        var list = new GLib.List<ChatInfo?>();
        foreach (var chat in chats_cache.get_values()) {
            list.append(chat);
        }
        queue_avatar_downloads(list);
    }

    public ChatInfo? get_chat(string jid) {
        if (chats_cache.contains(jid)) {
            return chats_cache[jid];
        }
        return null;
    }

    public GLib.List<ChatInfo?> get_all_chats() {
        var list = new GLib.List<ChatInfo?>();
        foreach (var chat in chats_cache.get_values()) {
            list.append(chat);
        }
        return list;
    }

    public void update_chat(ChatInfo chat) {
        chats_cache[chat.jid] = chat;
        
        if (chat_rows.contains(chat.jid)) {
            foreach (var row in chat_rows[chat.jid]) {
                row.bind_chat(chat);
            }
        }
        
        chat_updated(chat);
    }

    public void update_unread(string jid, int count) {
        if (chats_cache.contains(jid)) {
            var chat = chats_cache[jid];
            chat.unread = count;
            chats_cache[jid] = chat;
            
            if (chat_rows.contains(jid)) {
                foreach (var row in chat_rows[jid]) {
                    row.update_unread(count);
                }
            }
        }
    }

    private void on_message_received(string payload) {
        try {
            var parser = new Json.Parser();
            parser.load_from_data(payload);
            var obj = parser.get_root().get_object();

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

            // Update chat's last message and timestamp
            if (chats_cache.contains(msg.chat_jid)) {
                var chat = chats_cache[msg.chat_jid];
                chat.last_msg_text = msg.text;
                chat.last_ts = msg.timestamp;
                chat.unread += msg.from_me ? 0 : 1;
                chats_cache[msg.chat_jid] = chat;

                if (chat_rows.contains(msg.chat_jid)) {
                    foreach (var row in chat_rows[msg.chat_jid]) {
                        row.update_unread(chat.unread);
                        row.update_last_message(msg.text, msg.timestamp);
                    }
                }
            } else {
                // Completely new chat, schedule a debounced reload
                schedule_reload_chats();
            }

            message_received(msg);
        } catch (Error e) {
            stderr.printf("ChatManager: failed to parse message: %s\n", e.message);
        }
    }

    private void schedule_reload_chats() {
        if (reload_timeout_id != 0) {
            GLib.Source.remove(reload_timeout_id);
        }
        reload_timeout_id = GLib.Timeout.add(500, () => {
            reload_timeout_id = 0;
            load_chats();
            return false;
        });
    }

    private void on_chat_updated(string payload) {
        // Debounce reload to prevent thrashing on bursts
        schedule_reload_chats();
    }

    private void on_state_changed(string payload) {
        if (payload.contains("\"loggedIn\":true") || payload.contains("\"loggedIn\": true")) {
            // Re-load chats when logged in
            load_chats();
        }
    }
}