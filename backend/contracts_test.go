package main

import (
	"encoding/json"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestDBusContracts_JSONMarshaling(t *testing.T) {
	// 1. Test ChatInfoExtended marshaling matches spec
	chat := ChatInfoExtended{
		JID:         "5491112345678@s.whatsapp.net",
		Name:        "Carlos Gardel",
		AvatarPath:  "/home/user/.local/share/iris/avatars/carlos.jpg",
		LastTS:      1700000000,
		Unread:      3,
		IsGroup:     false,
		LastMsgText: "Hola, ¿cómo estás?",
		Presence:    "online",
	}

	data, err := json.Marshal(chat)
	require.NoError(t, err)

	var chatMap map[string]any
	require.NoError(t, json.Unmarshal(data, &chatMap))

	assert.Equal(t, "5491112345678@s.whatsapp.net", chatMap["jid"])
	assert.Equal(t, "Carlos Gardel", chatMap["name"])
	assert.Equal(t, "/home/user/.local/share/iris/avatars/carlos.jpg", chatMap["avatar_path"])
	assert.Equal(t, float64(1700000000), chatMap["last_ts"])
	assert.Equal(t, float64(3), chatMap["unread"])
	assert.Equal(t, false, chatMap["is_group"])
	assert.Equal(t, "Hola, ¿cómo estás?", chatMap["last_msg_text"])
	assert.Equal(t, "online", chatMap["presence"])

	// 2. Test ProfilePictureResult marshaling matches spec
	picResult := ProfilePictureResult{
		JID:        "5491112345678@s.whatsapp.net",
		AvatarPath: "/home/user/.local/share/iris/avatars/carlos.jpg",
		PictureID:  "pic_12345",
		FromCache:  true,
	}

	picData, err := json.Marshal(picResult)
	require.NoError(t, err)

	var picMap map[string]any
	require.NoError(t, json.Unmarshal(picData, &picMap))

	assert.Equal(t, "5491112345678@s.whatsapp.net", picMap["jid"])
	assert.Equal(t, "/home/user/.local/share/iris/avatars/carlos.jpg", picMap["avatar_path"])
	assert.Equal(t, "pic_12345", picMap["picture_id"])
	assert.Equal(t, true, picMap["from_cache"])
}
