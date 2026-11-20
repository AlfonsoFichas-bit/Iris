package main

// Contact representa la información de un contacto de WhatsApp
type Contact struct {
	JID        string `json:"jid"`
	Name       string `json:"name"`
	AvatarPath string `json:"avatar_path"`
	PictureID  string `json:"picture_id"`
	UpdatedAt  int64  `json:"updated_at"`
}
