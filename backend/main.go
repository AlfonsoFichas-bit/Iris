package main

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"github.com/godbus/dbus/v5"
	"go.mau.fi/whatsmeow/types"
)

const (
	busName   = "com.iris.App.Backend"
	objPath   = "/com/iris/App/Backend"
	ifaceName = "com.iris.App.Backend"
)

type WhatsAppClient interface {
	IsLoggedIn() bool
	Connect() error
	Disconnect()
	SendMessage(chatJID, text, replyTo string) (string, error)
	SendMedia(chatJID, path, caption, mediaType string) (string, error)
	MarkRead(chatJID string, ids []string) error
}

type Backend struct {
	conn     *dbus.Conn
	wa       WhatsAppClient
	resolver *ContactResolver
}

func NewBackend(wa WhatsAppClient, resolver *ContactResolver) *Backend {
	return &Backend{wa: wa, resolver: resolver}
}

func (b *Backend) getAppStore() *AppStore {
	if wa, ok := b.wa.(*WhatsApp); ok && wa != nil {
		return wa.appStore
	}
	return nil
}

func (b *Backend) getAvatarService() *AvatarService {
	if wa, ok := b.wa.(*WhatsApp); ok && wa != nil {
		return wa.avatarService
	}
	return nil
}

func (b *Backend) Ping() (string, error) {
	return "pong", nil
}

func (b *Backend) GetState() (string, error) {
	state := map[string]any{
		"connected": false,
		"loggedIn":  false,
	}
	if b.wa != nil {
		state["loggedIn"] = b.wa.IsLoggedIn()
	}
	out, _ := json.Marshal(state)
	return string(out), nil
}

func (b *Backend) Login() error {
	if b.wa == nil {
		return fmt.Errorf("whatsapp not initialized")
	}
	go func() {
		if err := b.wa.Connect(); err != nil {
			if b.conn != nil {
				b.conn.Emit(objPath, ifaceName+".ErrorOccurred", err.Error())
			}
		}
	}()
	time.Sleep(10 * time.Millisecond)
	return nil
}

func (b *Backend) Logout() error {
	if b.wa != nil {
		b.wa.Disconnect()
	}
	return nil
}

func (b *Backend) Connect() error {
	if b.wa == nil {
		return fmt.Errorf("whatsapp not initialized")
	}
	return b.wa.Connect()
}

func (b *Backend) Disconnect() error {
	if b.wa != nil {
		b.wa.Disconnect()
	}
	return nil
}

func (b *Backend) GetChats() (string, error) {
	store := b.getAppStore()
	if store == nil {
		return "[]", nil
	}

	chats, err := store.GetChatsExtended()
	if err != nil {
		return "[]", err
	}

	ctx := context.Background()
	// Enriquecer cada chat con nombre de contacto (si aún no lo tiene)
	for i := range chats {
		if chats[i].Name == "" && b.resolver != nil {
			chats[i].Name = b.resolver.ResolveChatName(ctx, chats[i].JID)
		}
	}

	out, _ := json.Marshal(chats)
	return string(out), nil
}

func (b *Backend) GetMessages(chatJID string, limit int, beforeID string) (string, error) {
	if chatJID == "" || limit <= 0 {
		return "[]", nil
	}
	store := b.getAppStore()
	if store == nil {
		return "[]", nil
	}
	msgs, err := store.GetMessages(chatJID, limit)
	if err != nil {
		return "[]", err
	}
	if strings.HasSuffix(chatJID, "@g.us") && b.resolver != nil {
		ctx := context.Background()
		resolved := make(map[string]string)
		for i := range msgs {
			if msgs[i].IsFromMe || msgs[i].Sender == "" {
				continue
			}
			if name, ok := resolved[msgs[i].Sender]; ok {
				msgs[i].SenderName = name
				continue
			}
			name := b.resolver.ResolveSenderName(ctx, msgs[i].Sender, "")
			resolved[msgs[i].Sender] = name
			msgs[i].SenderName = name
		}
	}
	out, _ := json.Marshal(msgs)
	return string(out), nil
}

func (b *Backend) SendMessage(chatJID, text, replyTo string) (string, error) {
	if b.wa == nil {
		return "", fmt.Errorf("whatsapp not initialized")
	}
	id, err := b.wa.SendMessage(chatJID, text, replyTo)
	if err != nil {
		return "", err
	}
	return id, nil
}

func (b *Backend) SendMedia(chatJID, path, caption, mediaType string) (string, error) {
	if b.wa == nil {
		return "", fmt.Errorf("whatsapp not initialized")
	}
	id, err := b.wa.SendMedia(chatJID, path, caption, mediaType)
	if err != nil {
		return "", err
	}
	return id, nil
}

func (b *Backend) MarkRead(chatJID string, ids []string) error {
	if b.wa == nil {
		return fmt.Errorf("whatsapp not initialized")
	}
	if err := b.wa.MarkRead(chatJID, ids); err != nil {
		return err
	}
	return nil
}

func (b *Backend) GetProfilePicture(jid string) (string, error) {
	if _, err := types.ParseJID(jid); err != nil {
		return "", fmt.Errorf("invalid JID format: %w", err)
	}

	avatarService := b.getAvatarService()
	if avatarService == nil {
		result := ProfilePictureResult{
			JID:       jid,
			FromCache: false,
			Error:     "avatar service not initialized",
		}
		out, _ := json.Marshal(result)
		return string(out), nil
	}

	ctx := context.Background()
	path, fromCache, err := avatarService.GetOrDownloadAvatar(ctx, jid)
	if err != nil {
		result := ProfilePictureResult{
			JID:       jid,
			FromCache: false,
			Error:     err.Error(),
		}
		out, _ := json.Marshal(result)
		return string(out), nil
	}

	result := ProfilePictureResult{
		JID:        jid,
		AvatarPath: path,
		FromCache:  fromCache,
	}
	if store := b.getAppStore(); store != nil {
		if c, err := store.GetContact(jid); err == nil {
			result.PictureID = c.PictureID
		}
	}
	out, _ := json.Marshal(result)
	return string(out), nil
}

func main() {
	dataDir := os.Getenv("HOME") + "/.local/share/iris"
	if err := os.MkdirAll(dataDir, 0700); err != nil {
		fmt.Fprintf(os.Stderr, "Failed to create data dir: %v\n", err)
		os.Exit(1)
	}

	wa, err := NewWhatsApp(dataDir)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Failed to initialize WhatsApp: %v\n", err)
		os.Exit(1)
	}

	resolver := NewContactResolver(wa.appStore, wa)
	wa.resolver = resolver
	avatarService := NewAvatarService(wa, wa.appStore, dataDir)
	wa.avatarService = avatarService

	conn, err := dbus.ConnectSessionBus()
	if err != nil {
		fmt.Fprintf(os.Stderr, "Failed to connect to session bus: %v\n", err)
		os.Exit(1)
	}
	reply, err := conn.RequestName(busName, dbus.NameFlagDoNotQueue)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Failed to request name: %v\n", err)
		os.Exit(1)
	}
	if reply != dbus.RequestNameReplyPrimaryOwner {
		fmt.Fprintf(os.Stderr, "Name already taken\n")
		os.Exit(1)
	}

	backend := NewBackend(wa, resolver)
	backend.conn = conn

	wa.OnQR = func(path string) {
		fmt.Printf("Emitting QRCode signal: %s\n", path)
		conn.Emit(objPath, ifaceName+".QRCode", path)
	}
	wa.OnStateChanged = func(state string) {
		fmt.Printf("Emitting StateChanged signal: %s\n", state)
		conn.Emit(objPath, ifaceName+".StateChanged", state)
	}
	wa.OnHistoryProgress = func(percent int) {
		conn.Emit(objPath, ifaceName+".HistorySyncProgress", fmt.Sprintf(`{"progress":%d}`, percent))
	}
	wa.OnMessageReceived = func(payload string) {
		conn.Emit(objPath, ifaceName+".MessageReceived", payload)
	}
	wa.OnChatUpdated = func(payload string) {
		conn.Emit(objPath, ifaceName+".ChatUpdated", payload)
	}

	exportErr := conn.ExportAll(backend, objPath, ifaceName)
	if exportErr != nil {
		fmt.Fprintf(os.Stderr, "Failed to export backend: %v\n", exportErr)
		os.Exit(1)
	}

	fmt.Println("Backend running on " + busName)

	sigCh := make(chan os.Signal, 1)
	signal.Notify(sigCh, syscall.SIGINT, syscall.SIGTERM)
	go func() {
		<-sigCh
		fmt.Println("\nShutting down...")
		wa.Disconnect()
		wa.appStore.Close()
		conn.Close()
		os.Exit(0)
	}()

	select {}
}
