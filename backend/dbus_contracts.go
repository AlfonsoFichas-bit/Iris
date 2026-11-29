package main

// ProfilePictureResult representa el resultado retornado por GetProfilePicture en D-Bus
type ProfilePictureResult struct {
	JID        string `json:"jid"`
	AvatarPath string `json:"avatar_path"`
	PictureID  string `json:"picture_id,omitempty"`
	FromCache  bool   `json:"from_cache"`
	Error      string `json:"error,omitempty"`
}

// ChatInfoExtended representa el objeto de chat enriquecido retornado por GetChats en D-Bus
type ChatInfoExtended struct {
	JID             string `json:"jid"`
	Name            string `json:"name"`
	AvatarPath      string `json:"avatar_path"`
	LastTS          int64  `json:"last_ts"`
	Unread          int    `json:"unread"`
	IsGroup         bool   `json:"is_group"`
	IsParent        bool   `json:"is_parent"`
	LinkedParentJID string `json:"linked_parent_jid,omitempty"`
	LastMsgText     string `json:"last_msg_text,omitempty"`
	Presence        string `json:"presence,omitempty"`
}
