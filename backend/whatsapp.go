package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	_ "github.com/mattn/go-sqlite3"
	"github.com/skip2/go-qrcode"
	"go.mau.fi/whatsmeow"
	"go.mau.fi/whatsmeow/proto/waE2E"
	"go.mau.fi/whatsmeow/store/sqlstore"
	"go.mau.fi/whatsmeow/types"
	"go.mau.fi/whatsmeow/types/events"
	waLog "go.mau.fi/whatsmeow/util/log"
	"google.golang.org/protobuf/proto"
)

type WhatsApp struct {
	dataDir       string
	store         *sqlstore.Container
	appStore      *AppStore
	client        *whatsmeow.Client
	qrPath        string
	avatarService *AvatarService

	OnQR              func(path string)
	OnStateChanged    func(state string)
	OnHistoryProgress func(percent int)
	OnMessageReceived func(payload string)
	OnChatUpdated     func(payload string)
}

func NewWhatsApp(dataDir string) (*WhatsApp, error) {
	if err := os.MkdirAll(dataDir, 0700); err != nil {
		return nil, err
	}
	wa := &WhatsApp{dataDir: dataDir, qrPath: filepath.Join(dataDir, "qr.png")}
	dbPath := filepath.Join(dataDir, "store.db")
	container, err := sqlstore.New(context.Background(), "sqlite3", "file:"+dbPath+"?_foreign_keys=on", waLog.Noop)
	if err != nil {
		return nil, err
	}
	wa.store = container
	appStore, err := NewAppStore(dataDir)
	if err != nil {
		return nil, err
	}
	wa.appStore = appStore
	device, err := container.GetFirstDevice(context.Background())
	if err != nil {
		return nil, err
	}
	wa.client = whatsmeow.NewClient(device, waLog.Noop)
	wa.client.AddEventHandler(wa.eventHandler)
	return wa, nil
}

func (w *WhatsApp) IsLoggedIn() bool {
	return w.client != nil && w.client.Store.ID != nil
}

func (w *WhatsApp) syncJoinedGroups() {
	if w.client == nil || w.appStore == nil {
		return
	}
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
		defer cancel()
		groups, err := w.client.GetJoinedGroups(ctx)
		if err != nil {
			return
		}
		for _, g := range groups {
			if g.Name != "" {
				_ = w.appStore.UpsertChat(Chat{
					JID:     g.JID.String(),
					Name:    g.Name,
					IsGroup: true,
				})
			}
		}
	}()
}

func (w *WhatsApp) Connect() error {
	if w.IsLoggedIn() {
		err := w.client.Connect()
		if err == nil {
			w.syncJoinedGroups()
			if w.OnStateChanged != nil {
				w.OnStateChanged(`{"connected":true,"loggedIn":true}`)
			}
		}
		return err
	}
	qrChan, err := w.client.GetQRChannel(context.Background())
	if err != nil {
		return err
	}
	go func() {
		for evt := range qrChan {
			if evt.Event == "code" {
				_ = qrcode.WriteFile(evt.Code, qrcode.Medium, 256, w.qrPath)
				if w.OnQR != nil {
					w.OnQR(w.qrPath)
				}
			} else if evt.Event == "success" {
				w.syncJoinedGroups()
				if w.OnStateChanged != nil {
					w.OnStateChanged(`{"connected":true,"loggedIn":true}`)
				}
			}
		}
	}()
	if err := w.client.Connect(); err != nil {
		return err
	}
	return nil
}

func (w *WhatsApp) Disconnect() {
	if w.client != nil {
		w.client.Disconnect()
	}
}

func (w *WhatsApp) QRPath() string { return w.qrPath }

func parseJID(s string) types.JID {
	jid, _ := types.ParseJID(s)
	return jid
}

var _ = strings.HasPrefix

func (w *WhatsApp) SendMessage(chatJID, text, replyTo string) (string, error) {
	jid, err := types.ParseJID(chatJID)
	if err != nil {
		return "", err
	}
	resp, err := w.client.SendMessage(context.Background(), jid, &waE2E.Message{
		Conversation: proto.String(text),
	}, whatsmeow.SendRequestExtra{})
	if err != nil {
		return "", err
	}
	msg := Message{
		ID:        string(resp.ID),
		ChatJID:   chatJID,
		Sender:    w.client.Store.ID.String(),
		Timestamp: resp.Timestamp.Unix(),
		Text:      text,
		IsFromMe:  true,
	}
	_ = w.appStore.InsertMessage(msg)
	if w.OnMessageReceived != nil {
		b, _ := json.Marshal(msg)
		w.OnMessageReceived(string(b))
	}
	return string(resp.ID), nil
}

func (w *WhatsApp) SendMedia(chatJID, path, caption, mediaType string) (string, error) {
	// Validate media path
	if err := ValidateMediaPath(path, w.dataDir); err != nil {
		return "", err
	}
	// Validate media type
	if err := ValidateMediaType(mediaType); err != nil {
		return "", err
	}
	jid, err := types.ParseJID(chatJID)
	if err != nil {
		return "", err
	}
	data, err := os.ReadFile(path)
	if err != nil {
		return "", err
	}

	mime := http.DetectContentType(data)

	var msg *waE2E.Message

	switch mediaType {
	case "image":
		uploadResp, err := w.client.Upload(context.Background(), data, whatsmeow.MediaImage)
		if err != nil {
			return "", err
		}
		msg = &waE2E.Message{
			ImageMessage: &waE2E.ImageMessage{
				URL:           proto.String(uploadResp.URL),
				DirectPath:    proto.String(uploadResp.DirectPath),
				MediaKey:      uploadResp.MediaKey,
				FileEncSHA256: uploadResp.FileEncSHA256,
				FileSHA256:    uploadResp.FileSHA256,
				FileLength:    proto.Uint64(uint64(len(data))),
				Mimetype:      proto.String(mime),
				Caption:       proto.String(caption),
			},
		}
	case "sticker":
		uploadResp, err := w.client.Upload(context.Background(), data, whatsmeow.MediaImage)
		if err != nil {
			return "", err
		}
		stickerMime := "image/webp"
		msg = &waE2E.Message{
			StickerMessage: &waE2E.StickerMessage{
				URL:           proto.String(uploadResp.URL),
				DirectPath:    proto.String(uploadResp.DirectPath),
				MediaKey:      uploadResp.MediaKey,
				FileEncSHA256: uploadResp.FileEncSHA256,
				FileSHA256:    uploadResp.FileSHA256,
				FileLength:    proto.Uint64(uint64(len(data))),
				Mimetype:      proto.String(stickerMime),
			},
		}
		mime = stickerMime
	default:
		return "", fmt.Errorf("unsupported media type: %s", mediaType)
	}

	resp, err := w.client.SendMessage(context.Background(), jid, msg, whatsmeow.SendRequestExtra{})
	if err != nil {
		return "", err
	}
	m := Message{
		ID:        string(resp.ID),
		ChatJID:   chatJID,
		Sender:    w.client.Store.ID.String(),
		Timestamp: resp.Timestamp.Unix(),
		Text:      caption,
		MediaPath: path,
		MediaMime: mime,
		IsFromMe:  true,
	}
	_ = w.appStore.InsertMessage(m)
	if w.OnMessageReceived != nil {
		b, _ := json.Marshal(m)
		w.OnMessageReceived(string(b))
	}
	return string(resp.ID), nil
}


func (w *WhatsApp) MarkRead(chatJID string, ids []string) error {
	jid, err := types.ParseJID(chatJID)
	if err != nil {
		return err
	}
	msgIDs := make([]types.MessageID, 0, len(ids))
	for _, id := range ids {
		msgIDs = append(msgIDs, types.MessageID(id))
	}
	err = w.client.MarkRead(context.Background(), msgIDs, time.Now(), jid, jid)
	if err != nil {
		return err
	}
	return w.appStore.MarkChatRead(chatJID)
}

func (w *WhatsApp) eventHandler(evt any) {
	switch v := evt.(type) {
	case *events.HistorySync:
		if v.Data == nil {
			return
		}
		convs := v.Data.GetConversations()
		total := len(convs)
		for i, c := range convs {
			jidStr := ""
			if c.ID != nil {
				jidStr = *c.ID
			}
			name := ""
			if c.Name != nil {
				name = *c.Name
			}
			unread := uint32(0)
			if c.UnreadCount != nil {
				unread = *c.UnreadCount
			}
			lastTS := int64(0)
			if c.LastMsgTimestamp != nil {
				lastTS = int64(*c.LastMsgTimestamp)
			}
			isGroup := false
			// best-effort group detection by JID suffix
			if len(jidStr) > 0 && (jidStr[len(jidStr)-5:] == "@g.us") {
				isGroup = true
			}
			_ = w.appStore.UpsertChat(Chat{
				JID:     jidStr,
				Name:    name,
				LastTS:  lastTS,
				Unread:  int(unread),
				IsGroup: isGroup,
			})
			for _, hm := range c.GetMessages() {
				if hm.Message == nil {
					continue
				}
				ev, err := w.client.ParseWebMessage(parseJID(jidStr), hm.Message)
				if err != nil || ev == nil {
					continue
				}
				text := ""
				if ev.Message != nil {
					if ev.Message.Conversation != nil {
						text = *ev.Message.Conversation
					} else if ev.Message.ExtendedTextMessage != nil && ev.Message.ExtendedTextMessage.Text != nil {
						text = *ev.Message.ExtendedTextMessage.Text
					}
				}
				_ = w.appStore.InsertMessage(Message{
					ID:        string(ev.Info.ID),
					ChatJID:   jidStr,
					Sender:    ev.Info.Sender.String(),
					Timestamp: ev.Info.Timestamp.Unix(),
					Text:      text,
					IsFromMe:  ev.Info.IsFromMe,
				})
			}
			if total > 0 && w.OnHistoryProgress != nil {
				w.OnHistoryProgress((i + 1) * 100 / total)
			}
		}
	case *events.Message:
		text := ""
		mediaPath := ""
		mediaMime := ""
		if v.Message != nil {
			if v.Message.Conversation != nil {
				text = *v.Message.Conversation
			} else if v.Message.ExtendedTextMessage != nil && v.Message.ExtendedTextMessage.Text != nil {
				text = *v.Message.ExtendedTextMessage.Text
			}
		}
		// try download image
		if img := v.Message.GetImageMessage(); img != nil {
			data, err := w.client.Download(context.Background(), img)
			if err == nil {
				mediaMime = img.GetMimetype()
				ext := ".bin"
				if mediaMime == "image/jpeg" {
					ext = ".jpg"
				} else if mediaMime == "image/png" {
					ext = ".png"
				}
				mediaPath = filepath.Join(w.dataDir, "media", string(v.Info.ID)+ext)
				_ = os.MkdirAll(filepath.Dir(mediaPath), 0700)
				_ = os.WriteFile(mediaPath, data, 0600)
			}
		}
		// try download sticker
		if str := v.Message.GetStickerMessage(); str != nil {
			data, err := w.client.Download(context.Background(), str)
			if err == nil {
				mediaMime = str.GetMimetype()
				ext := ".webp"
				mediaPath = filepath.Join(w.dataDir, "media", string(v.Info.ID)+ext)
				_ = os.MkdirAll(filepath.Dir(mediaPath), 0700)
				_ = os.WriteFile(mediaPath, data, 0600)
			}
		}
		msg := Message{
			ID:        string(v.Info.ID),
			ChatJID:   v.Info.Chat.String(),
			Sender:    v.Info.Sender.String(),
			Timestamp: v.Info.Timestamp.Unix(),
			Text:      text,
			MediaPath: mediaPath,
			MediaMime: mediaMime,
			IsFromMe:  v.Info.IsFromMe,
		}
		_ = w.appStore.InsertMessage(msg)
		// update chat
		_ = w.appStore.UpsertChat(Chat{
			JID:     v.Info.Chat.String(),
			Name:    v.Info.PushName,
			LastTS:  v.Info.Timestamp.Unix(),
			Unread:  1,
			IsGroup: v.Info.IsGroup,
		})
		if w.OnMessageReceived != nil {
			b, _ := json.Marshal(msg)
			w.OnMessageReceived(string(b))
		}
		if w.OnChatUpdated != nil {
			b, _ := json.Marshal(Chat{JID: v.Info.Chat.String(), LastTS: v.Info.Timestamp.Unix(), Unread: 1})
			w.OnChatUpdated(string(b))
		}
	}
}
