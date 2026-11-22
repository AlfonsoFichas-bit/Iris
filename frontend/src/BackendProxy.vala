using GLib;

[DBus (name = "com.iris.App.Backend")]
public interface BackendIface : Object {
    public abstract string ping () throws GLib.Error;
    public abstract string get_state () throws GLib.Error;
    public abstract void login () throws GLib.Error;
    public abstract void logout () throws GLib.Error;
    public abstract void connect () throws GLib.Error;
    public abstract void disconnect () throws GLib.Error;
    public abstract string get_chats () throws GLib.Error;
    public abstract string get_messages (string chat_jid, int limit, string before) throws GLib.Error;
    public abstract string send_message (string chat_jid, string text, string reply_to) throws GLib.Error;
    public abstract string send_media (string chat_jid, string path, string caption, string media_type) throws GLib.Error;
    public abstract void mark_read (string chat_jid, string[] ids) throws GLib.Error;
    public abstract string get_profile_picture (string jid) throws GLib.Error;
}

public class BackendProxy : Object {
    public DBusConnection conn;
    public BackendIface? proxy;

    public signal void state_changed (string payload);
    public signal void qr_code (string path);
    public signal void message_received (string payload);
    public signal void chat_updated (string payload);
    public signal void history_sync_progress (string payload);
    public signal void error_occurred (string message);

    public BackendProxy () {
        try {
            conn = Bus.get_sync (BusType.SESSION);
            proxy = Bus.get_proxy_sync<BackendIface> (BusType.SESSION, "com.iris.App.Backend", "/com/iris/App/Backend");
            uint sub_id = conn.signal_subscribe (null, "com.iris.App.Backend", null, "/com/iris/App/Backend", null, DBusSignalFlags.NONE, (c, sender, path, iface, member, parameters) => {
                string payload = "";
                if (parameters.n_children () > 0) {
                    Variant child = parameters.get_child_value (0);
                    if (child.is_of_type (VariantType.STRING)) {
                        payload = child.get_string ();
                    }
                }
                switch (member) {
                    case "StateChanged": state_changed (payload); break;
                    case "QRCode": qr_code (payload); break;
                    case "MessageReceived": message_received (payload); break;
                    case "ChatUpdated": chat_updated (payload); break;
                    case "HistorySyncProgress": history_sync_progress (payload); break;
                    case "ErrorOccurred": error_occurred (payload); break;
                }
            });
        } catch (Error e) {
            stderr.printf ("backend proxy init: %s\n", e.message);
        }
    }

    public string ping () throws GLib.Error {
        if (proxy == null) throw new IOError.FAILED ("no proxy");
        return proxy.ping ();
    }

    public string send_media (string chat_jid, string path, string caption, string media_type) throws GLib.Error {
        if (proxy == null) throw new IOError.FAILED ("no proxy");
        return proxy.send_media (chat_jid, path, caption, media_type);
    }

    public string get_state () throws GLib.Error {
        if (proxy == null) throw new IOError.FAILED ("no proxy");
        return proxy.get_state ();
    }

    public void login () throws GLib.Error {
        if (proxy == null) throw new IOError.FAILED ("no proxy");
        proxy.login ();
    }

    public void logout () throws GLib.Error {
        if (proxy == null) throw new IOError.FAILED ("no proxy");
        proxy.logout ();
    }

    public new void connect () throws GLib.Error {
        if (proxy == null) throw new IOError.FAILED ("no proxy");
        proxy.connect ();
    }

    public new void disconnect () throws GLib.Error {
        if (proxy == null) throw new IOError.FAILED ("no proxy");
        proxy.disconnect ();
    }

    public string get_chats () throws GLib.Error {
        if (proxy == null) throw new IOError.FAILED ("no proxy");
        return proxy.get_chats ();
    }

    public string get_messages (string chat_jid, int limit, string before) throws GLib.Error {
        if (proxy == null) throw new IOError.FAILED ("no proxy");
        return proxy.get_messages (chat_jid, limit, before);
    }

    public string send_message (string chat_jid, string text, string reply_to) throws GLib.Error {
        if (proxy == null) throw new IOError.FAILED ("no proxy");
        return proxy.send_message (chat_jid, text, reply_to);
    }

    public void mark_read (string chat_jid, string[] ids) throws GLib.Error {
        if (proxy == null) throw new IOError.FAILED ("no proxy");
        proxy.mark_read (chat_jid, ids);
    }

    public string get_profile_picture (string jid) throws GLib.Error {
        if (proxy == null) throw new IOError.FAILED ("no proxy");
        return proxy.get_profile_picture (jid);
    }
}