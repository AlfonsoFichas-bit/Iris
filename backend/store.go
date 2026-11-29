package main

import (
	"database/sql"
	"encoding/json"
	"path/filepath"

	_ "github.com/mattn/go-sqlite3"
)

type Chat struct {
	JID             string `json:"jid"`
	Name            string `json:"name"`
	LastTS          int64  `json:"last_ts"`
	Unread          int    `json:"unread"`
	IsGroup         bool   `json:"is_group"`
	IsParent        bool   `json:"is_parent"`
	LinkedParentJID string `json:"linked_parent_jid,omitempty"`
}

type Message struct {
	ID         string `json:"id"`
	ChatJID    string `json:"chat_jid"`
	Sender     string `json:"sender"`
	SenderName string `json:"sender_name,omitempty"`
	Timestamp  int64  `json:"timestamp"`
	Text       string `json:"text"`
	MediaPath  string `json:"media_path"`
	MediaMime  string `json:"media_mime"`
	IsFromMe   bool   `json:"is_from_me"`
}

type AppStore struct {
	db *sql.DB
}

func NewAppStore(dataDir string) (*AppStore, error) {
	dbPath := filepath.Join(dataDir, "app.db")
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		return nil, err
	}
	s := &AppStore{db: db}
	if err := s.migrate(); err != nil {
		return nil, err
	}
	return s, nil
}

func (s *AppStore) migrate() error {
	stmts := []string{
		`CREATE TABLE IF NOT EXISTS chats (
			jid TEXT PRIMARY KEY,
			name TEXT,
			last_ts INTEGER,
			unread INTEGER DEFAULT 0,
			is_group INTEGER DEFAULT 0,
			is_parent INTEGER DEFAULT 0,
			linked_parent_jid TEXT DEFAULT ''
		);`,
		`CREATE TABLE IF NOT EXISTS messages (
			id TEXT,
			chat_jid TEXT,
			sender TEXT,
			timestamp INTEGER,
			text TEXT,
			media_path TEXT,
			media_mime TEXT,
			is_from_me INTEGER DEFAULT 0,
			PRIMARY KEY (id, chat_jid)
		);`,
		`CREATE TABLE IF NOT EXISTS contacts (
			jid TEXT PRIMARY KEY,
			name TEXT NOT NULL DEFAULT '',
			avatar_path TEXT,
			picture_id TEXT,
			updated_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))
		);`,
		`CREATE INDEX IF NOT EXISTS idx_contacts_name ON contacts(name);`,
		`CREATE INDEX IF NOT EXISTS idx_messages_chat_ts ON messages(chat_jid, timestamp DESC);`,
		`CREATE INDEX IF NOT EXISTS idx_chats_last_ts ON chats(last_ts DESC);`,
		`UPDATE chats
		SET last_ts = (SELECT MAX(timestamp) FROM messages WHERE messages.chat_jid = chats.jid)
		WHERE (last_ts IS NULL OR last_ts = 0)
		  AND EXISTS (SELECT 1 FROM messages WHERE messages.chat_jid = chats.jid);`,
		`CREATE TRIGGER IF NOT EXISTS trg_contacts_updated
		AFTER UPDATE ON contacts
		BEGIN
			UPDATE contacts SET updated_at = strftime('%s', 'now') WHERE jid = NEW.jid;
		END;`,
	}
	// migrate older schemas
	for _, alt := range []string{
		`ALTER TABLE messages ADD COLUMN media_path TEXT`,
		`ALTER TABLE messages ADD COLUMN media_mime TEXT`,
		`ALTER TABLE chats ADD COLUMN is_parent INTEGER DEFAULT 0`,
		`ALTER TABLE chats ADD COLUMN linked_parent_jid TEXT DEFAULT ''`,
	} {
		_, _ = s.db.Exec(alt)
	}
	for _, st := range stmts {
		if _, err := s.db.Exec(st); err != nil {
			return err
		}
	}
	return nil
}

func (s *AppStore) UpsertChat(c Chat) error {
	_, err := s.db.Exec(`INSERT INTO chats (jid,name,last_ts,unread,is_group,is_parent,linked_parent_jid) VALUES (?,?,?,?,?,?,?)
		ON CONFLICT(jid) DO UPDATE SET
		    name = CASE WHEN excluded.name != '' AND (excluded.is_group = 1 OR chats.is_group = 0 OR chats.name = '' OR chats.name IS NULL) THEN excluded.name ELSE chats.name END,
		    last_ts = CASE WHEN excluded.last_ts > COALESCE(chats.last_ts, 0) THEN excluded.last_ts ELSE chats.last_ts END,
		    unread = excluded.unread,
		    is_group = CASE WHEN chats.is_group = 1 THEN 1 ELSE excluded.is_group END,
		    is_parent = CASE WHEN chats.is_parent = 1 OR excluded.is_parent = 1 THEN 1 ELSE 0 END,
		    linked_parent_jid = CASE WHEN excluded.linked_parent_jid != '' THEN excluded.linked_parent_jid ELSE COALESCE(chats.linked_parent_jid, '') END`,
		c.JID, c.Name, c.LastTS, c.Unread, boolToInt(c.IsGroup), boolToInt(c.IsParent), c.LinkedParentJID)
	return err
}

func (s *AppStore) TouchChat(jid, name string, timestamp int64, incrementUnread bool, isGroup bool) error {
	unreadInc := 0
	if incrementUnread {
		unreadInc = 1
	}
	_, err := s.db.Exec(`INSERT INTO chats (jid,name,last_ts,unread,is_group) VALUES (?,?,?,?,?)
		ON CONFLICT(jid) DO UPDATE SET
		    name = CASE WHEN excluded.name != '' AND (chats.is_group = 0 OR chats.name = '' OR chats.name IS NULL) THEN excluded.name ELSE chats.name END,
		    last_ts = CASE WHEN excluded.last_ts > COALESCE(chats.last_ts, 0) THEN excluded.last_ts ELSE chats.last_ts END,
		    unread = chats.unread + ?,
		    is_group = CASE WHEN chats.is_group = 1 THEN 1 ELSE excluded.is_group END`,
		jid, name, timestamp, unreadInc, boolToInt(isGroup), unreadInc)
	return err
}

func (s *AppStore) InsertMessage(m Message) error {
	_, err := s.db.Exec(`INSERT OR IGNORE INTO messages (id,chat_jid,sender,timestamp,text,media_path,media_mime,is_from_me) VALUES (?,?,?,?,?,?,?,?)`,
		m.ID, m.ChatJID, m.Sender, m.Timestamp, m.Text, m.MediaPath, m.MediaMime, boolToInt(m.IsFromMe))
	if err != nil {
		return err
	}
	_, _ = s.db.Exec(`UPDATE chats SET last_ts = CASE WHEN ? > COALESCE(last_ts, 0) THEN ? ELSE last_ts END WHERE jid = ?`,
		m.Timestamp, m.Timestamp, m.ChatJID)
	return nil
}

func (s *AppStore) GetChats() ([]Chat, error) {
	rows, err := s.db.Query(`SELECT jid,name,last_ts,unread,is_group,COALESCE(is_parent, 0),COALESCE(linked_parent_jid, '') FROM chats ORDER BY last_ts DESC`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var chats []Chat
	for rows.Next() {
		var c Chat
		var isGroup, isParent int
		if err := rows.Scan(&c.JID, &c.Name, &c.LastTS, &c.Unread, &isGroup, &isParent, &c.LinkedParentJID); err != nil {
			return nil, err
		}
		c.IsGroup = isGroup == 1
		c.IsParent = isParent == 1
		chats = append(chats, c)
	}
	return chats, nil
}

func (s *AppStore) GetMessages(chatJID string, limit int) ([]Message, error) {
	rows, err := s.db.Query(`SELECT id,chat_jid,sender,timestamp,text,media_path,media_mime,is_from_me FROM (SELECT id,chat_jid,sender,timestamp,text,media_path,media_mime,is_from_me FROM messages WHERE chat_jid=? ORDER BY timestamp DESC LIMIT ?) ORDER BY timestamp ASC`, chatJID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var msgs []Message
	if msgs == nil {
		msgs = []Message{}
	}
	for rows.Next() {
		var m Message
		var isFromMe int
		if err := rows.Scan(&m.ID, &m.ChatJID, &m.Sender, &m.Timestamp, &m.Text, &m.MediaPath, &m.MediaMime, &isFromMe); err != nil {
			return nil, err
		}
		m.IsFromMe = isFromMe == 1
		msgs = append(msgs, m)
	}
	return msgs, nil
}

func (s *AppStore) GetChatsJSON() (string, error) {
	chats, err := s.GetChats()
	if err != nil {
		return "[]", err
	}
	if chats == nil {
		chats = []Chat{}
	}
	out, _ := json.Marshal(chats)
	return string(out), nil
}

func (s *AppStore) GetChatsExtended() ([]ChatInfoExtended, error) {
	query := `
		SELECT c.jid,
		       CASE 
		           WHEN c.is_group = 1 AND ct.name != '' AND ct.name IS NOT NULL THEN ct.name
		           WHEN c.name != '' THEN c.name 
		           ELSE COALESCE(ct.name, '') 
		       END as name,
		       COALESCE(c.last_ts, 0) as last_ts,
		       c.unread,
		       c.is_group,
		       COALESCE(c.is_parent, 0) as is_parent,
		       COALESCE(c.linked_parent_jid, '') as linked_parent_jid,
		       COALESCE(ct.avatar_path, '') as avatar_path,
		       COALESCE((SELECT text FROM messages WHERE chat_jid=c.jid ORDER BY timestamp DESC LIMIT 1), '') as last_msg_text
		FROM chats c
		LEFT JOIN contacts ct ON ct.jid = c.jid
		ORDER BY c.last_ts DESC`
	rows, err := s.db.Query(query)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var chats []ChatInfoExtended
	for rows.Next() {
		var c ChatInfoExtended
		var isGroup, isParent int
		if err := rows.Scan(&c.JID, &c.Name, &c.LastTS, &c.Unread, &isGroup, &isParent, &c.LinkedParentJID, &c.AvatarPath, &c.LastMsgText); err != nil {
			return nil, err
		}
		c.IsGroup = isGroup == 1
		c.IsParent = isParent == 1
		chats = append(chats, c)
	}
	if chats == nil {
		chats = []ChatInfoExtended{}
	}
	return chats, nil
}

func (s *AppStore) MarkChatRead(chatJID string) error {
	_, err := s.db.Exec(`UPDATE chats SET unread=0 WHERE jid=?`, chatJID)
	return err
}

func boolToInt(b bool) int {
	if b {
		return 1
	}
	return 0
}

func (s *AppStore) Close() {
	if s.db != nil {
		s.db.Close()
	}
}

// UpsertContact guarda o actualiza un contacto
func (s *AppStore) UpsertContact(c Contact) error {
	_, err := s.db.Exec(`INSERT INTO contacts (jid, name, avatar_path, picture_id, updated_at)
		VALUES (?, ?, ?, ?, strftime('%s', 'now'))
		ON CONFLICT(jid) DO UPDATE SET 
		    name=excluded.name,
		    avatar_path=excluded.avatar_path,
		    picture_id=excluded.picture_id,
		    updated_at=excluded.updated_at`,
		c.JID, c.Name, c.AvatarPath, c.PictureID)
	return err
}

// UpsertContactNameIfEmpty guarda el nombre del contacto solo si aún no tiene uno guardado.
func (s *AppStore) UpsertContactNameIfEmpty(jid, name string) error {
	if jid == "" || name == "" {
		return nil
	}
	_, err := s.db.Exec(`INSERT INTO contacts (jid, name, avatar_path, picture_id, updated_at)
		VALUES (?, ?, '', '', strftime('%s', 'now'))
		ON CONFLICT(jid) DO UPDATE SET
		    name = CASE WHEN contacts.name IS NULL OR contacts.name = '' THEN excluded.name ELSE contacts.name END,
		    updated_at = strftime('%s', 'now')`,
		jid, name)
	return err
}

// GetContact obtiene un contacto de la base de datos
func (s *AppStore) GetContact(jid string) (Contact, error) {
	row := s.db.QueryRow(`SELECT jid, name, coalesce(avatar_path, ''), coalesce(picture_id, ''), updated_at FROM contacts WHERE jid=?`, jid)
	var c Contact
	err := row.Scan(&c.JID, &c.Name, &c.AvatarPath, &c.PictureID, &c.UpdatedAt)
	return c, err
}

// GetContactAvatarPath obtiene la ruta del avatar de un contacto
func (s *AppStore) GetContactAvatarPath(jid string) (string, error) {
	var path string
	err := s.db.QueryRow(`SELECT avatar_path FROM contacts WHERE jid=? AND avatar_path IS NOT NULL AND avatar_path != ''`, jid).Scan(&path)
	return path, err
}
