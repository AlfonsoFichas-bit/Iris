package main

import (
	"errors"
	"os"
	"path/filepath"
	"regexp"
	"strings"
)

var (
	// JID format: number@s.whatsapp.net (individual) or number@g.us (group)
	jidRegex = regexp.MustCompile(`^[0-9]+@(s\.whatsapp\.net|g\.us)$`)

	// Allowed media types for SendMedia
	allowedMediaTypes = map[string]bool{
		"image":    true,
		"video":    true,
		"document": true,
		"audio":    true,
		"sticker":  true,
	}

	// Max message length (WhatsApp limit)
	maxMessageLength = 4096

	// Max pagination limit
	maxLimit = 500
)

// ValidateChatJID validates a WhatsApp chat JID format
func ValidateChatJID(jid string) error {
	if jid == "" {
		return errors.New("chat JID is required")
	}
	if !jidRegex.MatchString(jid) {
		return errors.New("invalid chat JID format (expected: number@s.whatsapp.net or number@g.us)")
	}
	return nil
}

// ValidateMessageText validates message text content
func ValidateMessageText(text string) error {
	if len(text) > maxMessageLength {
		return errors.New("message too long (max 4096 characters)")
	}

	// Check for null bytes and other control characters that could cause issues
	for _, r := range text {
		if r < 32 && r != '\n' && r != '\r' && r != '\t' {
			return errors.New("message contains invalid control characters")
		}
	}

	return nil
}

// ValidateMediaPath validates a media file path for security
func ValidateMediaPath(path string, dataDir string) error {
	if path == "" {
		return errors.New("media path is required")
	}

	// Clean the path to resolve any . or .. components
	cleanPath := filepath.Clean(path)

	// Resolve to absolute path
	absPath, err := filepath.Abs(cleanPath)
	if err != nil {
		return errors.New("invalid file path")
	}

	// Check if file exists
	info, err := os.Stat(absPath)
	if err != nil {
		return errors.New("file does not exist or cannot be accessed")
	}

	// Must be a regular file (not directory, symlink, etc.)
	if !info.Mode().IsRegular() {
		return errors.New("path must be a regular file")
	}

	// Define allowed directories
	homeDir, _ := os.UserHomeDir()
	allowedDirs := []string{
		filepath.Join(dataDir, "media"),
		os.TempDir(),
		filepath.Join(homeDir, "Pictures"),
		filepath.Join(homeDir, "Videos"),
		filepath.Join(homeDir, "Downloads"),
		filepath.Join(homeDir, "Documents"),
	}

	// Check if the file is within allowed directories
	allowed := false
	for _, dir := range allowedDirs {
		absDir, _ := filepath.Abs(dir)
		rel, err := filepath.Rel(absDir, absPath)
		if err == nil && !strings.HasPrefix(rel, "..") {
			allowed = true
			break
		}
	}

	if !allowed {
		return errors.New("file path not in allowed directories")
	}

	// Check file size (WhatsApp limit: 100MB for media)
	const maxFileSize = 100 * 1024 * 1024 // 100MB
	if info.Size() > maxFileSize {
		return errors.New("file too large (max 100MB)")
	}

	return nil
}

// ValidateMediaType validates the media type parameter
func ValidateMediaType(mediaType string) error {
	if mediaType == "" {
		return errors.New("media type is required")
	}
	if !allowedMediaTypes[mediaType] {
		return errors.New("unsupported media type (allowed: image, video, document, audio, sticker)")
	}
	return nil
}

// ValidateLimit validates pagination limit
func ValidateLimit(limit int) error {
	if limit <= 0 {
		return errors.New("limit must be positive")
	}
	if limit > maxLimit {
		return errors.New("limit exceeds maximum (500)")
	}
	return nil
}

// ValidateReplyTo validates reply-to message ID
func ValidateReplyTo(replyTo string) error {
	if replyTo == "" {
		return nil // Optional field
	}
	// WhatsApp message IDs are typically alphanumeric with some special chars
	if len(replyTo) > 100 {
		return errors.New("reply-to ID too long")
	}
	return nil
}

// SanitizeFileName sanitizes a filename for safe storage
func SanitizeFileName(name string) string {
	// Replace problematic characters
	replacer := strings.NewReplacer(
		"..", "",
		"/", "_",
		"\\", "_",
		":", "_",
		"*", "_",
		"?", "_",
		"\"", "_",
		"<", "_",
		">", "_",
		"|", "_",
	)
	return replacer.Replace(name)
}
