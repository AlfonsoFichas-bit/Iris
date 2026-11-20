package main

import (
	"context"
	"strings"
	"sync"

	"go.mau.fi/whatsmeow/types"
)

// ContactResolver encapsula la lógica de resolución de nombres de contacto
type ContactResolver struct {
	store   *AppStore
	wa      *WhatsApp
	contact map[string]Contact // cache local
	mu      sync.RWMutex
}

// NewContactResolver crea un nuevo resolutor de contactos
func NewContactResolver(store *AppStore, wa *WhatsApp) *ContactResolver {
	return &ContactResolver{
		store:   store,
		wa:      wa,
		contact: make(map[string]Contact),
	}
}

// ResolveChatName obtiene el nombre de un contacto para un chat JID,
// usando una cadena de fallbacks: cache → ContactStore whatsmeow → GetGroupInfo → formatted JID
func (r *ContactResolver) ResolveChatName(ctx context.Context, chatJID string) string {
	r.mu.RLock()
	if c, ok := r.contact[chatJID]; ok && c.Name != "" {
		r.mu.RUnlock()
		return c.Name
	}
	r.mu.RUnlock()

	// Verificar si existe en la base de datos local
	if r.store != nil {
		if c, err := r.store.GetContact(chatJID); err == nil && c.Name != "" {
			r.mu.Lock()
			r.contact[chatJID] = c
			r.mu.Unlock()
			return c.Name
		}
	}

	parsedJID, parseErr := types.ParseJID(chatJID)

	// Fallback a ContactStore de whatsmeow si no es un grupo
	if parseErr == nil && r.wa != nil && r.wa.client != nil && r.wa.client.Store != nil && r.wa.client.Store.Contacts != nil {
		contactInfo, err := r.wa.client.Store.Contacts.GetContact(ctx, parsedJID)
		if err == nil && contactInfo.Found {
			name := contactInfo.FullName
			if name == "" {
				name = contactInfo.FirstName
			}
			if name == "" {
				name = contactInfo.PushName
			}
			if name == "" {
				name = contactInfo.BusinessName
			}
			if name != "" {
				c := Contact{JID: chatJID, Name: name}
				r.UpsertContact(c)
				return name
			}
		}

		// Fallback para grupos: si es un grupo (@g.us), programar consulta en background
		// para no bloquear la llamada D-Bus de listado de chats con latencia de red.
		if parsedJID.Server == types.GroupServer {
			go func(gj types.JID, cjid string) {
				if r.wa == nil || r.wa.client == nil {
					return
				}
				groupInfo, err := r.wa.client.GetGroupInfo(context.Background(), gj)
				if err == nil && groupInfo != nil && groupInfo.Name != "" {
					r.UpsertContact(Contact{JID: cjid, Name: groupInfo.Name})
					if r.store != nil {
						_ = r.store.UpsertChat(Chat{JID: cjid, Name: groupInfo.Name, IsGroup: true})
					}
				}
			}(parsedJID, chatJID)
		}
	}

	// Fallback final: JID formateado
	return formatJIDForDisplay(chatJID)
}

// formatJIDForDisplay formatea un JID para exhibición cuando no hay nombre disponible
func formatJIDForDisplay(jid string) string {
	if idx := strings.Index(jid, "@"); idx > 0 {
		num := jid[:idx]
		if len(num) >= 10 {
			// Formato internacional básico legible: +CC ...
			return "+" + num
		}
	}
	return jid
}

// GetContact obtiene un contacto de la cache o de la base de datos
func (r *ContactResolver) GetContact(jid string) (Contact, error) {
	r.mu.RLock()
	if c, ok := r.contact[jid]; ok {
		r.mu.RUnlock()
		return c, nil
	}
	r.mu.RUnlock()

	if r.store != nil {
		c, err := r.store.GetContact(jid)
		if err == nil {
			r.mu.Lock()
			r.contact[jid] = c
			r.mu.Unlock()
			return c, nil
		}
		return c, err
	}
	return Contact{}, nil
}

// UpsertContact guarda o actualiza un contacto en la cache y base de datos
func (r *ContactResolver) UpsertContact(c Contact) {
	r.mu.Lock()
	r.contact[c.JID] = c
	r.mu.Unlock()

	if r.store != nil {
		_ = r.store.UpsertContact(c)
	}
}
