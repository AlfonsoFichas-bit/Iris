package main

import (
	"context"
	"os"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestFormatJIDForDisplay(t *testing.T) {
	tests := []struct {
		jid      string
		expected string
	}{
		{"5491123456789@s.whatsapp.net", "+5491123456789"},
		{"12345678901@s.whatsapp.net", "+12345678901"},
		{"123@s.whatsapp.net", "123@s.whatsapp.net"},
		{"rawstring", "rawstring"},
		{"1234567890@g.us", "+1234567890"},
	}

	for _, tt := range tests {
		t.Run(tt.jid, func(t *testing.T) {
			got := formatJIDForDisplay(tt.jid)
			assert.Equal(t, tt.expected, got)
		})
	}
}

func TestContactResolver_FallbackScenarios(t *testing.T) {
	tmpDir, err := os.MkdirTemp("", "iris-resolver-test-*")
	require.NoError(t, err)
	defer os.RemoveAll(tmpDir)

	store, err := NewAppStore(tmpDir)
	require.NoError(t, err)
	defer store.Close()

	resolver := NewContactResolver(store, nil)
	ctx := context.Background()

	// Scenario 1: Memory cache hit
	jid1 := "5491111111111@s.whatsapp.net"
	resolver.UpsertContact(Contact{JID: jid1, Name: "En Memoria"})
	assert.Equal(t, "En Memoria", resolver.ResolveChatName(ctx, jid1))

	// Scenario 2: DB cache hit
	jid2 := "5492222222222@s.whatsapp.net"
	err = store.UpsertContact(Contact{JID: jid2, Name: "En Base De Datos"})
	require.NoError(t, err)
	resolverFresh := NewContactResolver(store, nil)
	assert.Equal(t, "En Base De Datos", resolverFresh.ResolveChatName(ctx, jid2))

	// Scenario 3: Fallback to formatJIDForDisplay when no contact in cache or client
	jid3 := "5493333333333@s.whatsapp.net"
	assert.Equal(t, "+5493333333333", resolver.ResolveChatName(ctx, jid3))

	// Scenario 4: GetContact method
	c, err := resolver.GetContact(jid1)
	require.NoError(t, err)
	assert.Equal(t, "En Memoria", c.Name)
}

func TestContactResolver_ResolveSenderName(t *testing.T) {
	tempDir := t.TempDir()
	store, err := NewAppStore(tempDir)
	require.NoError(t, err)
	defer store.Close()

	resolver := NewContactResolver(store, nil)
	ctx := context.Background()

	// Normalizes AD device suffix and uses pushName fallback, persisting if empty
	name := resolver.ResolveSenderName(ctx, "5491144445555:12@s.whatsapp.net", "Ana")
	assert.Equal(t, "Ana", name)

	// Subsequent lookup without pushName resolves from persisted contact
	resolverFresh := NewContactResolver(store, nil)
	assert.Equal(t, "Ana", resolverFresh.ResolveSenderName(ctx, "5491144445555@s.whatsapp.net", ""))

	// UpsertContactNameIfEmpty does not overwrite existing contact name
	err = store.UpsertContactNameIfEmpty("5491144445555@s.whatsapp.net", "Otro Nombre")
	require.NoError(t, err)
	c, err := store.GetContact("5491144445555@s.whatsapp.net")
	require.NoError(t, err)
	assert.Equal(t, "Ana", c.Name)

	// Fallback to formatted phone when no name or pushName exists
	assert.Equal(t, "+5491166667777", resolverFresh.ResolveSenderName(ctx, "5491166667777@s.whatsapp.net", ""))
}
