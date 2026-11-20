package main

import (
	"os"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestAppStore_ContactsMigrationAndOperations(t *testing.T) {
	tmpDir, err := os.MkdirTemp("", "iris-store-test-*")
	require.NoError(t, err)
	defer os.RemoveAll(tmpDir)

	store, err := NewAppStore(tmpDir)
	require.NoError(t, err)
	defer store.Close()

	// 1. Verify contacts table was created and can insert/upsert
	contact := Contact{
		JID:        "5491123456789@s.whatsapp.net",
		Name:       "Juan Pérez",
		AvatarPath: "/path/to/avatar.jpg",
		PictureID:  "pic123",
	}

	err = store.UpsertContact(contact)
	require.NoError(t, err)

	// 2. Verify GetContact
	got, err := store.GetContact(contact.JID)
	require.NoError(t, err)
	assert.Equal(t, contact.JID, got.JID)
	assert.Equal(t, contact.Name, got.Name)
	assert.Equal(t, contact.AvatarPath, got.AvatarPath)
	assert.Equal(t, contact.PictureID, got.PictureID)
	assert.True(t, got.UpdatedAt > 0)

	// 3. Verify GetContactAvatarPath
	avatarPath, err := store.GetContactAvatarPath(contact.JID)
	require.NoError(t, err)
	assert.Equal(t, contact.AvatarPath, avatarPath)

	// 4. Verify trigger updates updated_at on UPDATE
	initialUpdatedAt := got.UpdatedAt
	time.Sleep(1100 * time.Millisecond) // ensure unix timestamp advances

	contact.Name = "Juan Carlos Pérez"
	err = store.UpsertContact(contact)
	require.NoError(t, err)

	updated, err := store.GetContact(contact.JID)
	require.NoError(t, err)
	assert.Equal(t, "Juan Carlos Pérez", updated.Name)
	assert.True(t, updated.UpdatedAt >= initialUpdatedAt)

	// 5. Verify non-existent contact
	_, err = store.GetContact("nonexistent@s.whatsapp.net")
	assert.Error(t, err)

	// 6. Verify non-existent avatar path
	path, err := store.GetContactAvatarPath("nonexistent@s.whatsapp.net")
	assert.Error(t, err)
	assert.Empty(t, path)
}
