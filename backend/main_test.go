package main

import (
	"encoding/json"
	"os"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestBackend_GetChats_Enriched(t *testing.T) {
	tmpDir, err := os.MkdirTemp("", "iris-backend-test-*")
	require.NoError(t, err)
	defer os.RemoveAll(tmpDir)

	store, err := NewAppStore(tmpDir)
	require.NoError(t, err)
	defer store.Close()

	// Seed chats in store
	chat1 := Chat{
		JID:     "5491122334455@s.whatsapp.net",
		Name:    "",
		LastTS:  1000,
		Unread:  2,
		IsGroup: false,
	}
	require.NoError(t, store.UpsertChat(chat1))

	// Pre-populate contact name in store
	contact1 := Contact{
		JID:        chat1.JID,
		Name:       "María López",
		AvatarPath: "/avatars/maria.jpg",
	}
	require.NoError(t, store.UpsertContact(contact1))

	wa := &WhatsApp{appStore: store}
	resolver := NewContactResolver(store, wa)
	backend := NewBackend(wa, resolver)

	jsonStr, dbusErr := backend.GetChats()
	require.Nil(t, dbusErr)

	var chats []ChatInfoExtended
	err = json.Unmarshal([]byte(jsonStr), &chats)
	require.NoError(t, err)
	require.Len(t, chats, 1)

	assert.Equal(t, chat1.JID, chats[0].JID)
	assert.Equal(t, "María López", chats[0].Name)
	assert.Equal(t, "/avatars/maria.jpg", chats[0].AvatarPath)
	assert.Equal(t, 2, chats[0].Unread)
}
