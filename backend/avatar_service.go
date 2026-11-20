package main

import (
	"context"
	"crypto/sha256"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"go.mau.fi/whatsmeow"
	"go.mau.fi/whatsmeow/types"
)

const (
	avatarsDirName = "avatars"
	maxAvatarSize  = 5 * 1024 * 1024 // 5MB
	avatarTimeout  = 15 * time.Second
)

type AvatarService struct {
	wa          *WhatsApp
	store       *AppStore
	avatarsDir  string
	httpClient  *http.Client
	downloading map[string]chan string
	mu          sync.Mutex
}

func NewAvatarService(wa *WhatsApp, store *AppStore, dataDir string) *AvatarService {
	avatarsDir := filepath.Join(dataDir, avatarsDirName)
	_ = os.MkdirAll(avatarsDir, 0700)

	return &AvatarService{
		wa:          wa,
		store:       store,
		avatarsDir:  avatarsDir,
		httpClient:  &http.Client{Timeout: avatarTimeout},
		downloading: make(map[string]chan string),
	}
}

func (s *AvatarService) GetOrDownloadAvatar(ctx context.Context, jid string) (string, bool, error) {
	// 1. Verificar cache local
	if s.store != nil {
		if contact, err := s.store.GetContact(jid); err == nil && contact.AvatarPath != "" {
			if _, err := os.Stat(contact.AvatarPath); err == nil {
				return contact.AvatarPath, true, nil // cache hit
			}
		}
	}

	// 2. Deduplicación: si ya se está descargando para este JID, esperar en su canal
	s.mu.Lock()
	if ch, exists := s.downloading[jid]; exists {
		s.mu.Unlock()
		select {
		case path := <-ch:
			return path, true, nil
		case <-ctx.Done():
			return "", false, ctx.Err()
		}
	}

	ch := make(chan string, 1)
	s.downloading[jid] = ch
	s.mu.Unlock()

	defer func() {
		s.mu.Lock()
		delete(s.downloading, jid)
		s.mu.Unlock()
	}()

	// 3. Descargar avatar
	path, err := s.downloadAvatar(ctx, jid)
	if err != nil {
		close(ch)
		return "", false, err
	}

	ch <- path
	close(ch)
	return path, false, nil
}

func (s *AvatarService) downloadAvatar(ctx context.Context, jid string) (string, error) {
	if s.wa == nil || s.wa.client == nil {
		return "", fmt.Errorf("whatsapp not initialized")
	}

	parsedJID, err := types.ParseJID(jid)
	if err != nil {
		return "", fmt.Errorf("invalid jid: %w", err)
	}

	var existingID string
	if s.store != nil {
		if contact, err := s.store.GetContact(jid); err == nil {
			existingID = contact.PictureID
		}
	}

	params := &whatsmeow.GetProfilePictureParams{ExistingID: existingID}
	picInfo, err := s.wa.client.GetProfilePictureInfo(ctx, parsedJID, params)
	if err != nil {
		if errors.Is(err, whatsmeow.ErrProfilePictureNotSet) || errors.Is(err, whatsmeow.ErrProfilePictureUnauthorized) {
			return "", nil
		}
		return "", fmt.Errorf("get profile picture info: %w", err)
	}
	if picInfo == nil {
		if existingID != "" && s.store != nil {
			if contact, err := s.store.GetContact(jid); err == nil && contact.AvatarPath != "" {
				if _, err := os.Stat(contact.AvatarPath); err == nil {
					return contact.AvatarPath, nil
				}
			}
		}
		return "", nil
	}

	if existingID != "" && existingID == picInfo.ID && s.store != nil {
		if contact, err := s.store.GetContact(jid); err == nil && contact.AvatarPath != "" {
			if _, err := os.Stat(contact.AvatarPath); err == nil {
				return contact.AvatarPath, nil
			}
		}
	}

	if picInfo.URL == "" {
		return "", nil
	}

	req, err := http.NewRequestWithContext(ctx, "GET", picInfo.URL, nil)
	if err != nil {
		return "", fmt.Errorf("create avatar request: %w", err)
	}
	resp, err := s.httpClient.Do(req)
	if err != nil {
		return "", fmt.Errorf("download avatar: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("avatar download failed with status: %d", resp.StatusCode)
	}

	limited := io.LimitReader(resp.Body, maxAvatarSize+1)
	data, err := io.ReadAll(limited)
	if err != nil {
		return "", fmt.Errorf("read avatar: %w", err)
	}
	if len(data) > maxAvatarSize {
		return "", fmt.Errorf("avatar exceeds maximum size of 5MB")
	}

	mimeType := http.DetectContentType(data)
	if !strings.HasPrefix(mimeType, "image/") {
		return "", fmt.Errorf("invalid content type: %s", mimeType)
	}

	hash := sha256.Sum256(data)
	ext := ".jpg"
	if mimeType == "image/png" {
		ext = ".png"
	}
	filename := fmt.Sprintf("%x%s", hash[:16], ext)
	avatarPath := filepath.Join(s.avatarsDir, filename)

	tmpPath := avatarPath + ".tmp"
	if err := os.WriteFile(tmpPath, data, 0600); err != nil {
		return "", fmt.Errorf("write avatar: %w", err)
	}
	if err := os.Rename(tmpPath, avatarPath); err != nil {
		_ = os.Remove(tmpPath)
		return "", fmt.Errorf("rename avatar: %w", err)
	}

	if s.store != nil {
		contact := Contact{
			JID:        jid,
			AvatarPath: avatarPath,
			PictureID:  picInfo.ID,
		}
		if existing, err := s.store.GetContact(jid); err == nil && existing.Name != "" {
			contact.Name = existing.Name
		}
		_ = s.store.UpsertContact(contact)
	}

	log.Printf("Avatar downloaded and cached: jid=%s path=%s picture_id=%s size=%d", jid, avatarPath, picInfo.ID, len(data))
	return avatarPath, nil
}
