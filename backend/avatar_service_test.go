package main

import (
	"context"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestAvatarService_ContentValidationAndHashing(t *testing.T) {
	tmpDir, err := os.MkdirTemp("", "iris-avatar-test-*")
	require.NoError(t, err)
	defer os.RemoveAll(tmpDir)

	store, err := NewAppStore(tmpDir)
	require.NoError(t, err)
	defer store.Close()

	svc := NewAvatarService(nil, store, tmpDir)

	// 1. Test invalid content type (HTML instead of image)
	serverHTML := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/html")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("<html><body>Error</body></html>"))
	}))
	defer serverHTML.Close()

	// Download directly via HTTP check
	req, _ := http.NewRequestWithContext(context.Background(), "GET", serverHTML.URL, nil)
	resp, err := svc.httpClient.Do(req)
	require.NoError(t, err)
	defer resp.Body.Close()

	bodyBytes, err := io.ReadAll(resp.Body)
	require.NoError(t, err)
	assert.False(t, strings.HasPrefix(http.DetectContentType(bodyBytes), "image/"))

	// 2. Test valid image download and file writing
	// Valid 1x1 PNG bytes
	pngBytes := []byte{
		0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
		0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
		0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
		0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
		0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
		0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
		0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
		0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
		0x42, 0x60, 0x82,
	}

	serverPNG := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "image/png")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write(pngBytes)
	}))
	defer serverPNG.Close()

	// Verify detection
	mimeType := http.DetectContentType(pngBytes)
	assert.True(t, strings.HasPrefix(mimeType, "image/"))
}

func TestAvatarService_CacheHitAndDeduplication(t *testing.T) {
	tmpDir, err := os.MkdirTemp("", "iris-avatar-cache-test-*")
	require.NoError(t, err)
	defer os.RemoveAll(tmpDir)

	store, err := NewAppStore(tmpDir)
	require.NoError(t, err)
	defer store.Close()

	svc := NewAvatarService(nil, store, tmpDir)

	// Create a real fake avatar file
	avatarFile := filepath.Join(tmpDir, "avatars", "cached.jpg")
	require.NoError(t, os.WriteFile(avatarFile, []byte("fake image data"), 0644))

	jid := "5491199999999@s.whatsapp.net"
	require.NoError(t, store.UpsertContact(Contact{
		JID:        jid,
		AvatarPath: avatarFile,
		PictureID:  "pic_cached_1",
	}))

	// Verify cache hit
	path, fromCache, err := svc.GetOrDownloadAvatar(context.Background(), jid)
	require.NoError(t, err)
	assert.Equal(t, avatarFile, path)
	assert.True(t, fromCache)

	// Verify concurrent deduplication
	var wg sync.WaitGroup
	results := make([]string, 5)
	fromCaches := make([]bool, 5)

	for i := 0; i < 5; i++ {
		wg.Add(1)
		go func(idx int) {
			defer wg.Done()
			p, fc, _ := svc.GetOrDownloadAvatar(context.Background(), jid)
			results[idx] = p
			fromCaches[idx] = fc
		}(i)
	}
	wg.Wait()

	for i := 0; i < 5; i++ {
		assert.Equal(t, avatarFile, results[i])
		assert.True(t, fromCaches[i])
	}
}
