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
	if parseErr != nil {
		return formatJIDForDisplay(chatJID)
	}

	// Si es un grupo (@g.us), programar consulta en background
	if parsedJID.Server == types.GroupServer {
		if r.wa != nil && r.wa.client != nil {
			go func(gj types.JID, cjid string) {
				groupInfo, err := r.wa.client.GetGroupInfo(context.Background(), gj)
				if err == nil && groupInfo != nil && groupInfo.Name != "" {
					r.UpsertContact(Contact{JID: cjid, Name: groupInfo.Name})
					if r.store != nil {
						linkedParent := ""
						if !groupInfo.LinkedParentJID.IsEmpty() {
							linkedParent = groupInfo.LinkedParentJID.String()
						}
						_ = r.store.UpsertChat(Chat{
							JID:             cjid,
							Name:            groupInfo.Name,
							IsGroup:         true,
							IsParent:        groupInfo.IsParent,
							LinkedParentJID: linkedParent,
						})
					}
				}
			}(parsedJID, chatJID)
		}
		return formatJIDForDisplay(chatJID)
	}

	// Para contactos individuales: resolver LID a Phone Number si es necesario
	lookupJID := parsedJID
	if lookupJID.Server == types.HiddenUserServer && r.wa != nil && r.wa.client != nil && r.wa.client.Store != nil {
		if altJID, _ := r.wa.client.Store.GetAltJID(ctx, lookupJID); !altJID.IsEmpty() {
			lookupJID = altJID
		}
	}

	// Verificar si es el propio usuario (chat consigo mismo)
	if r.wa != nil && r.wa.client != nil && r.wa.client.Store != nil && r.wa.client.Store.ID != nil {
		if lookupJID.User == r.wa.client.Store.ID.User {
			name := "Tú"
			c := Contact{JID: chatJID, Name: name}
			r.UpsertContact(c)
			return name
		}
	}

	// Fallback a ContactStore de whatsmeow
	if r.wa != nil && r.wa.client != nil && r.wa.client.Store != nil && r.wa.client.Store.Contacts != nil {
		contactInfo, err := r.wa.client.Store.Contacts.GetContact(ctx, lookupJID)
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
	}

	// Fallback final: JID formateado (usando lookupJID si se resolvió desde LID)
	return formatJIDForDisplay(lookupJID.String())
}

// ResolveSenderName resuelve el nombre legible de un remitente (por ejemplo en grupos),
// normalizando el JID sin dispositivo, consultando contactos/LID y usando pushName como respaldo.
func (r *ContactResolver) ResolveSenderName(ctx context.Context, senderJID string, pushName string) string {
	if senderJID == "" {
		return ""
	}

	normalized := senderJID
	parsedJID, parseErr := types.ParseJID(senderJID)
	if parseErr == nil {
		parsedJID = parsedJID.ToNonAD()
		normalized = parsedJID.String()
	}

	r.mu.RLock()
	if c, ok := r.contact[normalized]; ok && c.Name != "" {
		r.mu.RUnlock()
		return c.Name
	}
	r.mu.RUnlock()

	if r.store != nil {
		if c, err := r.store.GetContact(normalized); err == nil && c.Name != "" {
			r.mu.Lock()
			r.contact[normalized] = c
			r.mu.Unlock()
			return c.Name
		}
	}

	if parseErr != nil {
		if pushName != "" {
			return pushName
		}
		return formatJIDForDisplay(senderJID)
	}

	lookupJID := parsedJID
	if lookupJID.Server == types.HiddenUserServer && r.wa != nil && r.wa.client != nil && r.wa.client.Store != nil {
		if altJID, _ := r.wa.client.Store.GetAltJID(ctx, lookupJID); !altJID.IsEmpty() {
			lookupJID = altJID.ToNonAD()
		}
	}

	if r.wa != nil && r.wa.client != nil && r.wa.client.Store != nil && r.wa.client.Store.ID != nil {
		if lookupJID.User == r.wa.client.Store.ID.User {
			return "Tú"
		}
	}

	if r.wa != nil && r.wa.client != nil && r.wa.client.Store != nil && r.wa.client.Store.Contacts != nil {
		for _, candidate := range []types.JID{lookupJID, parsedJID} {
			contactInfo, err := r.wa.client.Store.Contacts.GetContact(ctx, candidate)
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
					if r.store != nil {
						_ = r.store.UpsertContactNameIfEmpty(normalized, name)
					}
					r.mu.Lock()
					r.contact[normalized] = Contact{JID: normalized, Name: name}
					r.mu.Unlock()
					return name
				}
			}
			if lookupJID.String() == parsedJID.String() {
				break
			}
		}
	}

	if pushName != "" {
		if r.store != nil {
			_ = r.store.UpsertContactNameIfEmpty(normalized, pushName)
		}
		r.mu.Lock()
		r.contact[normalized] = Contact{JID: normalized, Name: pushName}
		r.mu.Unlock()
		return pushName
	}

	return formatJIDForDisplay(lookupJID.String())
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
