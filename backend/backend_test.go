package main

import (
	"encoding/json"
	"errors"
	"strings"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/mock"
	"github.com/stretchr/testify/require"
	"go.mau.fi/whatsmeow/proto/waE2E"
	"go.mau.fi/whatsmeow/types"
	"go.mau.fi/whatsmeow/types/events"
	"google.golang.org/protobuf/proto"
)

// =============================================================================
// MOCKS
// =============================================================================

// MockWhatsApp is a mock implementation of the WhatsApp interface for testing
type MockWhatsApp struct {
	mock.Mock
}

func (m *MockWhatsApp) IsLoggedIn() bool {
	args := m.Called()
	return args.Bool(0)
}

func (m *MockWhatsApp) Connect() error {
	args := m.Called()
	return args.Error(0)
}

func (m *MockWhatsApp) Disconnect() {
	m.Called()
}

func (m *MockWhatsApp) SendMessage(chatJID, text, replyTo string) (string, error) {
	args := m.Called(chatJID, text, replyTo)
	return args.String(0), args.Error(1)
}

func (m *MockWhatsApp) SendMedia(chatJID, path, caption, mediaType string) (string, error) {
	args := m.Called(chatJID, path, caption, mediaType)
	return args.String(0), args.Error(1)
}

func (m *MockWhatsApp) MarkRead(chatJID string, ids []string) error {
	args := m.Called(chatJID, ids)
	return args.Error(0)
}

func (m *MockWhatsApp) QRPath() string {
	args := m.Called()
	return args.String(0)
}

// MockAppStore is a mock implementation of AppStore for testing
type MockAppStore struct {
	mock.Mock
}

func (m *MockAppStore) GetChats() ([]Chat, error) {
	args := m.Called()
	return args.Get(0).([]Chat), args.Error(1)
}

func (m *MockAppStore) GetMessages(chatJID string, limit int) ([]Message, error) {
	args := m.Called(chatJID, limit)
	return args.Get(0).([]Message), args.Error(1)
}

func (m *MockAppStore) GetChatsJSON() (string, error) {
	args := m.Called()
	return args.String(0), args.Error(1)
}

func (m *MockAppStore) MarkChatRead(chatJID string) error {
	args := m.Called(chatJID)
	return args.Error(0)
}

// =============================================================================
// TEST HELPERS
// =============================================================================

func createTestBackend(wa *MockWhatsApp) *Backend {
	return &Backend{wa: wa}
}

func createTestChats() []Chat {
	return []Chat{
		{JID: "123@s.whatsapp.net", Name: "Test User", LastTS: 1000, Unread: 0, IsGroup: false},
		{JID: "456@g.us", Name: "Test Group", LastTS: 2000, Unread: 5, IsGroup: true},
	}
}

func createTestMessages() []Message {
	return []Message{
		{ID: "msg1", ChatJID: "123@s.whatsapp.net", Sender: "123@s.whatsapp.net", Timestamp: 1000, Text: "Hello", IsFromMe: false},
		{ID: "msg2", ChatJID: "123@s.whatsapp.net", Sender: "me@s.whatsapp.net", Timestamp: 2000, Text: "Hi there", IsFromMe: true},
	}
}

// =============================================================================
// BACKEND METHOD TESTS
// =============================================================================

// --- Ping Tests ---

func TestBackend_Ping(t *testing.T) {
	b := &Backend{}
	result, err := b.Ping()

	assert.NoError(t, err)
	assert.Equal(t, "pong", result)
}

// --- GetState Tests ---

func TestBackend_GetState_NilWhatsApp(t *testing.T) {
	b := &Backend{wa: nil}
	result, err := b.GetState()

	require.NoError(t, err)
	var state map[string]bool
	require.NoError(t, json.Unmarshal([]byte(result), &state))
	assert.False(t, state["connected"])
	assert.False(t, state["loggedIn"])
}

func TestBackend_GetState_NotLoggedIn(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("IsLoggedIn").Return(false)

	b := &Backend{wa: mockWA}
	result, err := b.GetState()

	require.NoError(t, err)
	var state map[string]bool
	require.NoError(t, json.Unmarshal([]byte(result), &state))
	assert.False(t, state["connected"])
	assert.False(t, state["loggedIn"])
	mockWA.AssertExpectations(t)
}

func TestBackend_GetState_LoggedIn(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("IsLoggedIn").Return(true)

	b := &Backend{wa: mockWA}
	result, err := b.GetState()

	require.NoError(t, err)
	var state map[string]bool
	require.NoError(t, json.Unmarshal([]byte(result), &state))
	assert.False(t, state["connected"]) // connected only true after Connect() succeeds
	assert.True(t, state["loggedIn"])
	mockWA.AssertExpectations(t)
}

// --- Login Tests ---

func TestBackend_Login_NilWhatsApp(t *testing.T) {
	b := &Backend{wa: nil}
	err := b.Login()

	assert.Error(t, err)
	assert.Contains(t, err.Error(), "whatsapp not initialized")
}

func TestBackend_Login_Success(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("Connect").Return(nil)

	b := &Backend{wa: mockWA}
	err := b.Login()

	assert.NoError(t, err)
	mockWA.AssertExpectations(t)
}

func TestBackend_Login_ConnectError(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("Connect").Return(errors.New("connection failed"))

	b := &Backend{wa: mockWA}
	err := b.Login()

	// Login doesn't return error from Connect (it's async), just starts the goroutine
	assert.NoError(t, err)
	mockWA.AssertExpectations(t)
}

// --- Logout Tests ---

func TestBackend_Logout_NilWhatsApp(t *testing.T) {
	b := &Backend{wa: nil}
	err := b.Logout()

	assert.NoError(t, err) // No-op when nil
}

func TestBackend_Logout_Success(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("Disconnect").Return()

	b := &Backend{wa: mockWA}
	err := b.Logout()

	assert.NoError(t, err)
	mockWA.AssertExpectations(t)
}

// --- Connect Tests ---

func TestBackend_Connect_NilWhatsApp(t *testing.T) {
	b := &Backend{wa: nil}
	err := b.Connect()

	assert.Error(t, err)
	assert.Contains(t, err.Error(), "whatsapp not initialized")
}

func TestBackend_Connect_Success(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("Connect").Return(nil)

	b := &Backend{wa: mockWA}
	err := b.Connect()

	assert.NoError(t, err)
	mockWA.AssertExpectations(t)
}

// --- Disconnect Tests ---

func TestBackend_Disconnect_NilWhatsApp(t *testing.T) {
	b := &Backend{wa: nil}
	err := b.Disconnect()

	assert.NoError(t, err) // No-op when nil
}

func TestBackend_Disconnect_Success(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("Disconnect").Return()

	b := &Backend{wa: mockWA}
	err := b.Disconnect()

	assert.NoError(t, err)
	mockWA.AssertExpectations(t)
}

// --- GetChats Tests ---

func TestBackend_GetChats_NilStore(t *testing.T) {
	b := &Backend{wa: &WhatsApp{appStore: nil}}
	result, err := b.GetChats()

	assert.NoError(t, err)
	assert.Equal(t, "[]", result)
}

func TestBackend_GetChats_WithStore(t *testing.T) {
	mockStore := new(MockAppStore)
	mockStore.On("GetChatsJSON").Return(`[{"jid":"123@s.whatsapp.net","name":"Test"}]`, nil)

	mockWA := new(MockWhatsApp)
	mockWA.On("IsLoggedIn").Return(true)

	// We can't easily inject mockStore into WhatsApp struct in current design
	// This test documents expected behavior
	b := &Backend{wa: mockWA}
	result, err := b.GetChats()

	assert.NoError(t, err)
	// Actual implementation returns "[]" when appStore is nil
	assert.Equal(t, "[]", result)
}

// --- GetMessages Tests ---

func TestBackend_GetMessages_NilStore(t *testing.T) {
	b := &Backend{wa: &WhatsApp{appStore: nil}}
	result, err := b.GetMessages("123@s.whatsapp.net", 50, "")

	assert.NoError(t, err)
	assert.Equal(t, "[]", result)
}

func TestBackend_GetMessages_InvalidLimit(t *testing.T) {
	b := &Backend{wa: &WhatsApp{appStore: nil}}

	// Negative limit
	result, err := b.GetMessages("123@s.whatsapp.net", -1, "")
	assert.NoError(t, err)
	assert.Equal(t, "[]", result)

	// Zero limit
	result, err = b.GetMessages("123@s.whatsapp.net", 0, "")
	assert.NoError(t, err)
	assert.Equal(t, "[]", result)
}

func TestBackend_GetMessages_EmptyJID(t *testing.T) {
	b := &Backend{wa: &WhatsApp{appStore: nil}}
	result, err := b.GetMessages("", 50, "")

	assert.NoError(t, err)
	assert.Equal(t, "[]", result)
}

// --- SendMessage Tests ---

func TestBackend_SendMessage_NilWhatsApp(t *testing.T) {
	b := &Backend{wa: nil}
	id, err := b.SendMessage("123@s.whatsapp.net", "Hello", "")

	assert.Error(t, err)
	assert.Contains(t, err.Error(), "not initialized")
	assert.Empty(t, id)
}

func TestBackend_SendMessage_Success(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("SendMessage", "123@s.whatsapp.net", "Hello", "").Return("msg-id-123", nil)

	b := &Backend{wa: mockWA}
	id, err := b.SendMessage("123@s.whatsapp.net", "Hello", "")

	assert.NoError(t, err)
	assert.Equal(t, "msg-id-123", id)
	mockWA.AssertExpectations(t)
}

func TestBackend_SendMessage_Error(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("SendMessage", mock.Anything, mock.Anything, mock.Anything).Return("", errors.New("send failed"))

	b := &Backend{wa: mockWA}
	id, err := b.SendMessage("123@s.whatsapp.net", "Hello", "")

	assert.Error(t, err)
	assert.Contains(t, err.Error(), "send failed")
	assert.Empty(t, id)
	mockWA.AssertExpectations(t)
}

func TestBackend_SendMessage_WithReplyTo(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("SendMessage", "123@s.whatsapp.net", "Reply", "msg-to-reply").Return("msg-id-456", nil)

	b := &Backend{wa: mockWA}
	id, err := b.SendMessage("123@s.whatsapp.net", "Reply", "msg-to-reply")

	assert.NoError(t, err)
	assert.Equal(t, "msg-id-456", id)
	mockWA.AssertExpectations(t)
}

// --- SendMedia Tests ---

func TestBackend_SendMedia_NilWhatsApp(t *testing.T) {
	b := &Backend{wa: nil}
	id, err := b.SendMedia("123@s.whatsapp.net", "/path/to/image.jpg", "Caption", "image")

	assert.Error(t, err)
	assert.Contains(t, err.Error(), "not initialized")
	assert.Empty(t, id)
}

func TestBackend_SendMedia_Success(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("SendMedia", "123@s.whatsapp.net", "/path/to/image.jpg", "Caption", "image").Return("msg-id-789", nil)

	b := &Backend{wa: mockWA}
	id, err := b.SendMedia("123@s.whatsapp.net", "/path/to/image.jpg", "Caption", "image")

	assert.NoError(t, err)
	assert.Equal(t, "msg-id-789", id)
	mockWA.AssertExpectations(t)
}

func TestBackend_SendMedia_Video(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("SendMedia", "123@s.whatsapp.net", "/path/to/video.mp4", "Video caption", "video").Return("msg-id-video", nil)

	b := &Backend{wa: mockWA}
	id, err := b.SendMedia("123@s.whatsapp.net", "/path/to/video.mp4", "Video caption", "video")

	assert.NoError(t, err)
	assert.Equal(t, "msg-id-video", id)
	mockWA.AssertExpectations(t)
}

func TestBackend_SendMedia_Error(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("SendMedia", mock.Anything, mock.Anything, mock.Anything, mock.Anything).Return("", errors.New("upload failed"))

	b := &Backend{wa: mockWA}
	id, err := b.SendMedia("123@s.whatsapp.net", "/path/to/image.jpg", "Caption", "image")

	assert.Error(t, err)
	assert.Contains(t, err.Error(), "upload failed")
	assert.Empty(t, id)
	mockWA.AssertExpectations(t)
}

// --- MarkRead Tests ---

func TestBackend_MarkRead_NilWhatsApp(t *testing.T) {
	b := &Backend{wa: nil}
	err := b.MarkRead("123@s.whatsapp.net", []string{"msg1", "msg2"})

	assert.Error(t, err)
	assert.Contains(t, err.Error(), "not initialized")
}

func TestBackend_MarkRead_EmptyIDs(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("MarkRead", "123@s.whatsapp.net", []string{}).Return(nil)

	b := &Backend{wa: mockWA}
	err := b.MarkRead("123@s.whatsapp.net", []string{})

	assert.NoError(t, err) // Should succeed (no-op)
	mockWA.AssertExpectations(t)
}

func TestBackend_MarkRead_Success(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("MarkRead", "123@s.whatsapp.net", []string{"msg1", "msg2", "msg3"}).Return(nil)

	b := &Backend{wa: mockWA}
	err := b.MarkRead("123@s.whatsapp.net", []string{"msg1", "msg2", "msg3"})

	assert.NoError(t, err)
	mockWA.AssertExpectations(t)
}

func TestBackend_MarkRead_Error(t *testing.T) {
	mockWA := new(MockWhatsApp)
	mockWA.On("MarkRead", mock.Anything, mock.Anything).Return(errors.New("mark read failed"))

	b := &Backend{wa: mockWA}
	err := b.MarkRead("123@s.whatsapp.net", []string{"msg1"})

	assert.Error(t, err)
	assert.Contains(t, err.Error(), "mark read failed")
	mockWA.AssertExpectations(t)
}

// =============================================================================
// VALIDATION TESTS
// =============================================================================

func TestValidateChatJID(t *testing.T) {
	tests := []struct {
		name    string
		jid     string
		wantErr bool
	}{
		{"valid individual", "1234567890@s.whatsapp.net", false},
		{"valid group", "1234567890@g.us", false},
		{"empty", "", true},
		{"invalid format", "invalid", true},
		{"missing domain", "1234567890", true},
		{"wrong domain", "1234567890@whatsapp.com", true},
		{"with special chars", "123-456@s.whatsapp.net", true},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			err := ValidateChatJID(tt.jid)
			if tt.wantErr {
				assert.Error(t, err)
			} else {
				assert.NoError(t, err)
			}
		})
	}
}

func TestValidateMessageText(t *testing.T) {
	tests := []struct {
		name    string
		text    string
		wantErr bool
	}{
		{"normal text", "Hello, world!", false},
		{"empty", "", false},
		{"max length", strings.Repeat("a", 4096), false},
		{"over max length", strings.Repeat("a", 4097), true},
		{"with newline", "Line 1\nLine 2", false},
		{"with tab", "Col1\tCol2", false},
		{"with null byte", "Hello\x00World", true},
		{"with control char", "Hello\x01World", true},
		{"unicode", "Hello 👋 世界", false},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			err := ValidateMessageText(tt.text)
			if tt.wantErr {
				assert.Error(t, err)
			} else {
				assert.NoError(t, err)
			}
		})
	}
}

func TestValidateLimit(t *testing.T) {
	tests := []struct {
		name    string
		limit   int
		wantErr bool
	}{
		{"default", 50, false},
		{"min", 1, false},
		{"max", 500, false},
		{"zero", 0, true},
		{"negative", -1, true},
		{"over max", 501, true},
		{"way over", 1000, true},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			err := ValidateLimit(tt.limit)
			if tt.wantErr {
				assert.Error(t, err)
			} else {
				assert.NoError(t, err)
			}
		})
	}
}

func TestValidateMediaType(t *testing.T) {
	tests := []struct {
		name    string
		mtype   string
		wantErr bool
	}{
		{"image", "image", false},
		{"video", "video", false},
		{"document", "document", false},
		{"audio", "audio", false},
		{"sticker", "sticker", false},
		{"empty", "", true},
		{"invalid", "exe", true},
		{"script", "sh", true},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			err := ValidateMediaType(tt.mtype)
			if tt.wantErr {
				assert.Error(t, err)
			} else {
				assert.NoError(t, err)
			}
		})
	}
}

func TestValidateReplyTo(t *testing.T) {
	tests := []struct {
		name    string
		replyTo string
		wantErr bool
	}{
		{"empty", "", false},
		{"normal", "msg-123", false},
		{"long", string(make([]byte, 101)), true},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			err := ValidateReplyTo(tt.replyTo)
			if tt.wantErr {
				assert.Error(t, err)
			} else {
				assert.NoError(t, err)
			}
		})
	}
}

// =============================================================================
// RATE LIMITER TESTS
// =============================================================================

func TestRateLimiter_Allow(t *testing.T) {
	rl := NewRateLimiter(3, time.Minute)

	// First 3 requests allowed
	assert.True(t, rl.Allow("key1"))
	assert.True(t, rl.Allow("key1"))
	assert.True(t, rl.Allow("key1"))

	// 4th request denied
	assert.False(t, rl.Allow("key1"))

	// Different key has its own limit
	assert.True(t, rl.Allow("key2"))
	assert.True(t, rl.Allow("key2"))
	assert.True(t, rl.Allow("key2"))
	assert.False(t, rl.Allow("key2"))
}

func TestRateLimiter_Remaining(t *testing.T) {
	rl := NewRateLimiter(5, time.Minute)

	assert.Equal(t, 5, rl.Remaining("key1"))
	rl.Allow("key1")
	assert.Equal(t, 4, rl.Remaining("key1"))
	rl.Allow("key1")
	assert.Equal(t, 3, rl.Remaining("key1"))
}

func TestRateLimiter_Reset(t *testing.T) {
	rl := NewRateLimiter(2, time.Minute)

	rl.Allow("key1")
	rl.Allow("key1")
	assert.False(t, rl.Allow("key1"))

	rl.Reset("key1")
	assert.True(t, rl.Allow("key1"))
	assert.True(t, rl.Allow("key1"))
	assert.False(t, rl.Allow("key1"))
}

func TestRateLimiter_ResetAll(t *testing.T) {
	rl := NewRateLimiter(2, time.Minute)

	rl.Allow("key1")
	rl.Allow("key2")

	rl.ResetAll()
	assert.Equal(t, 2, rl.Remaining("key1"))
	assert.Equal(t, 2, rl.Remaining("key2"))
}

func TestRateLimiter_AllowWithConfig(t *testing.T) {
	rl := NewRateLimiter(10, time.Minute) // Default not used

	config := RateLimitConfig{
		Limit:  2,
		Window: time.Minute,
		Key:    "custom",
	}

	assert.True(t, rl.AllowWithConfig("key1", config))
	assert.True(t, rl.AllowWithConfig("key1", config))
	assert.False(t, rl.AllowWithConfig("key1", config))
}

func TestDefaultRateLimiters(t *testing.T) {
	limiters := DefaultRateLimiters()

	// Check all expected limiters exist
	expected := []string{
		"send_message", "send_media", "get_messages",
		"get_chats", "login", "connect", "mark_read", "get_state",
	}

	for _, name := range expected {
		assert.Contains(t, limiters, name, "missing limiter: %s", name)
		assert.NotNil(t, limiters[name])
	}

	// Verify limits are reasonable
	assert.Equal(t, 30, limiters["send_message"].limit)
	assert.Equal(t, 10, limiters["send_media"].limit)
	assert.Equal(t, 5, limiters["login"].limit)
}

func TestRateLimitMiddleware_Check(t *testing.T) {
	middleware := NewRateLimitMiddleware()

	// Should allow within limits
	err := middleware.Check("send_message", "chat1")
	assert.NoError(t, err)

	// Should deny when exceeded (30 per minute)
	for i := 0; i < 30; i++ {
		middleware.Check("send_message", "chat1")
	}
	err = middleware.Check("send_message", "chat1")
	assert.Error(t, err)
	assert.True(t, IsRateLimitError(err))

	// Different chat should have separate limit
	err = middleware.Check("send_message", "chat2")
	assert.NoError(t, err)
}

// =============================================================================
// INTEGRATION-STYLE TESTS (using real AppStore)
// =============================================================================

func TestAppStore_Integration(t *testing.T) {
	// Create temporary directory for test database
	tmpDir := t.TempDir()

	store, err := NewAppStore(tmpDir)
	require.NoError(t, err)
	defer store.Close()

	// Test UpsertChat and GetChats
	chat := Chat{
		JID:     "123@s.whatsapp.net",
		Name:    "Test User",
		LastTS:  1000,
		Unread:  5,
		IsGroup: false,
	}

	err = store.UpsertChat(chat)
	require.NoError(t, err)

	chats, err := store.GetChats()
	require.NoError(t, err)
	require.Len(t, chats, 1)
	assert.Equal(t, chat.JID, chats[0].JID)
	assert.Equal(t, chat.Name, chats[0].Name)
	assert.Equal(t, chat.Unread, chats[0].Unread)

	// Test GetChatsJSON
	jsonStr, err := store.GetChatsJSON()
	require.NoError(t, err)
	assert.Contains(t, jsonStr, "123@s.whatsapp.net")
	assert.Contains(t, jsonStr, "Test User")

	// Test InsertMessage and GetMessages
	msg := Message{
		ID:        "msg-1",
		ChatJID:   "123@s.whatsapp.net",
		Sender:    "123@s.whatsapp.net",
		Timestamp: 1000,
		Text:      "Hello",
		IsFromMe:  false,
	}

	err = store.InsertMessage(msg)
	require.NoError(t, err)

	messages, err := store.GetMessages("123@s.whatsapp.net", 50)
	require.NoError(t, err)
	require.Len(t, messages, 1)
	assert.Equal(t, msg.ID, messages[0].ID)
	assert.Equal(t, msg.Text, messages[0].Text)

	// Test MarkChatRead
	err = store.MarkChatRead("123@s.whatsapp.net")
	require.NoError(t, err)

	chats, err = store.GetChats()
	require.NoError(t, err)
	assert.Equal(t, 0, chats[0].Unread)
}

func TestAppStore_GetMessages_Order(t *testing.T) {
	tmpDir := t.TempDir()
	store, err := NewAppStore(tmpDir)
	require.NoError(t, err)
	defer store.Close()

	// Insert messages in random order
	baseTime := int64(1000)
	for i := 0; i < 10; i++ {
		msg := Message{
			ID:        string(rune('a' + i)),
			ChatJID:   "123@s.whatsapp.net",
			Sender:    "123@s.whatsapp.net",
			Timestamp: baseTime + int64(i),
			Text:      string(rune('a' + i)),
			IsFromMe:  false,
		}
		require.NoError(t, store.InsertMessage(msg))
	}

	// GetMessages should return in ASC order (oldest first)
	messages, err := store.GetMessages("123@s.whatsapp.net", 50)
	require.NoError(t, err)
	require.Len(t, messages, 10)

	for i := 1; i < len(messages); i++ {
		assert.True(t, messages[i-1].Timestamp <= messages[i].Timestamp,
			"messages should be ordered by timestamp ASC")
	}
}

func TestAppStore_GetMessages_Limit(t *testing.T) {
	tmpDir := t.TempDir()
	store, err := NewAppStore(tmpDir)
	require.NoError(t, err)
	defer store.Close()

	// Insert 20 messages
	for i := 0; i < 20; i++ {
		msg := Message{
			ID:        string(rune(i)),
			ChatJID:   "123@s.whatsapp.net",
			Sender:    "123@s.whatsapp.net",
			Timestamp: int64(i),
			Text:      string(rune(i)),
			IsFromMe:  false,
		}
		require.NoError(t, store.InsertMessage(msg))
	}

	// Test various limits
	msgs5, _ := store.GetMessages("123@s.whatsapp.net", 5)
	assert.Len(t, msgs5, 5)

	msgs10, _ := store.GetMessages("123@s.whatsapp.net", 10)
	assert.Len(t, msgs10, 10)

	msgs100, _ := store.GetMessages("123@s.whatsapp.net", 100)
	assert.Len(t, msgs100, 20) // Should return all 20, not 100
}

func TestWhatsApp_EventHandler_PushNameNotOverwrittenWhenFromMe(t *testing.T) {
	tmpDir := t.TempDir()
	store, err := NewAppStore(tmpDir)
	require.NoError(t, err)
	defer store.Close()

	wa := &WhatsApp{appStore: store}

	contactJID := parseJID("1234567890@s.whatsapp.net")
	myJID := parseJID("9876543210@s.whatsapp.net")

	// 1. Simular mensaje saliente (IsFromMe = true con PushName del usuario)
	outgoingEvt := &events.Message{
		Info: types.MessageInfo{
			ID: "msg-out-1",
			MessageSource: types.MessageSource{
				Chat:     contactJID,
				Sender:   myJID,
				IsFromMe: true,
				IsGroup:  false,
			},
			PushName:  "MyOwnProfileName",
			Timestamp: time.Now(),
		},
		Message: &waE2E.Message{
			Conversation: proto.String("Hola"),
		},
	}

	wa.eventHandler(outgoingEvt)

	chats, err := store.GetChats()
	require.NoError(t, err)
	require.Len(t, chats, 1)
	assert.Equal(t, contactJID.String(), chats[0].JID)
	// El nombre del chat NO debe ser el PushName del propio usuario
	assert.Empty(t, chats[0].Name, "Chat name should remain empty on outgoing message, not overwritten with user's push name")

	// 2. Simular mensaje entrante (IsFromMe = false con PushName del contacto)
	incomingEvt := &events.Message{
		Info: types.MessageInfo{
			ID: "msg-in-1",
			MessageSource: types.MessageSource{
				Chat:     contactJID,
				Sender:   contactJID,
				IsFromMe: false,
				IsGroup:  false,
			},
			PushName:  "Alice",
			Timestamp: time.Now(),
		},
		Message: &waE2E.Message{
			Conversation: proto.String("Hola!"),
		},
	}

	wa.eventHandler(incomingEvt)

	chats, err = store.GetChats()
	require.NoError(t, err)
	require.Len(t, chats, 1)
	assert.Equal(t, "Alice", chats[0].Name, "Chat name should be updated to contact's push name on incoming message")
}

// =============================================================================
// BENCHMARKS
// =============================================================================

func BenchmarkBackend_Ping(b *testing.B) {
	backend := &Backend{}
	for i := 0; i < b.N; i++ {
		backend.Ping()
	}
}

func BenchmarkValidateChatJID(b *testing.B) {
	for i := 0; i < b.N; i++ {
		ValidateChatJID("1234567890@s.whatsapp.net")
	}
}

func BenchmarkRateLimiter_Allow(b *testing.B) {
	rl := NewRateLimiter(1000, time.Minute)
	for i := 0; i < b.N; i++ {
		rl.Allow("key")
	}
}

func TestInspectWebP(t *testing.T) {
	// Animated VP8X (512x512, animation flag 0x02)
	vp8xAnim := []byte{
		'R', 'I', 'F', 'F', 22, 0, 0, 0, 'W', 'E', 'B', 'P',
		'V', 'P', '8', 'X', 10, 0, 0, 0,
		0x02, 0, 0, 0, // flags: animated
		0xff, 0x01, 0x00, // width - 1 = 511 => 512
		0xff, 0x01, 0x00, // height - 1 = 511 => 512
	}
	anim, w, h := inspectWebP(vp8xAnim)
	assert.True(t, anim)
	assert.Equal(t, uint32(512), w)
	assert.Equal(t, uint32(512), h)

	// Static VP8X (256x128, no animation flag)
	vp8xStatic := []byte{
		'R', 'I', 'F', 'F', 22, 0, 0, 0, 'W', 'E', 'B', 'P',
		'V', 'P', '8', 'X', 10, 0, 0, 0,
		0x10, 0, 0, 0, // flags: alpha only
		0xff, 0x00, 0x00, // 256
		0x7f, 0x00, 0x00, // 128
	}
	anim, w, h = inspectWebP(vp8xStatic)
	assert.False(t, anim)
	assert.Equal(t, uint32(256), w)
	assert.Equal(t, uint32(128), h)

	// Invalid / non-WebP data
	anim, w, h = inspectWebP([]byte("not a webp"))
	assert.False(t, anim)
	assert.Equal(t, uint32(0), w)
	assert.Equal(t, uint32(0), h)
}
