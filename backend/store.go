package main

import (
	"database/sql"
	"encoding/json"
	"path/filepath"

	_ "github.com/mattn/go-sqlite3"
)

type Chat struct {
	JID      string `json:"jid"`
	Name     string `json:"name"`
	LastTS   int64  `json:"last_ts"`
	Unread   int    `json:"unread"`
	IsGroup  bool   `json:"is_group"`
}

type Message struct {
	ID        string `json:"id"`
	ChatJID   string `json:"chat_jid"`
	Sender    string `json:"sender"`
	Timestamp int64  `json:"timestamp"`
	Text      string `json:"text"`
	MediaPath string `json:"media_path"`
	MediaMime string `json:"media_mime"`
	IsFromMe  bool   `json:"is_from_me"`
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
			is_group INTEGER DEFAULT 0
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
	_, err := s.db.Exec(`INSERT INTO chats (jid,name,last_ts,unread,is_group) VALUES (?,?,?,?,?)
		ON CONFLICT(jid) DO UPDATE SET name=excluded.name,last_ts=excluded.last_ts,unread=excluded.unread,is_group=excluded.is_group`,
		c.JID, c.Name, c.LastTS, c.Unread, boolToInt(c.IsGroup))
	return err
}

func (s *AppStore) InsertMessage(m Message) error {
	_, err := s.db.Exec(`INSERT OR IGNORE INTO messages (id,chat_jid,sender,timestamp,text,media_path,media_mime,is_from_me) VALUES (?,?,?,?,?,?,?,?)`,
		m.ID, m.ChatJID, m.Sender, m.Timestamp, m.Text, m.MediaPath, m.MediaMime, boolToInt(m.IsFromMe))
	return err
}

func (s *AppStore) GetChats() ([]Chat, error) {
	rows, err := s.db.Query(`SELECT jid,name,last_ts,unread,is_group FROM chats ORDER BY last_ts DESC`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var chats []Chat
	for rows.Next() {
		var c Chat
		var isGroup int
		if err := rows.Scan(&c.JID, &c.Name, &c.LastTS, &c.Unread, &isGroup); err != nil {
			return nil, err
		}
		c.IsGroup = isGroup == 1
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
