package main

import (
	"errors"
	"sync"
	"time"
)

// RateLimiter implements a sliding window rate limiter
type RateLimiter struct {
	mu       sync.Mutex
	requests map[string][]time.Time
	limit    int
	window   time.Duration
}

// RateLimitConfig holds configuration for a specific rate limit rule
type RateLimitConfig struct {
	Limit  int           // Maximum requests allowed
	Window time.Duration // Time window for the limit
	Key    string        // Identifier for this rule
}

// NewRateLimiter creates a new rate limiter with default configuration
func NewRateLimiter(limit int, window time.Duration) *RateLimiter {
	return &RateLimiter{
		requests: make(map[string][]time.Time),
		limit:    limit,
		window:   window,
	}
}

// Allow checks if a request is allowed for the given key
// Returns true if allowed, false if rate limited
func (rl *RateLimiter) Allow(key string) bool {
	rl.mu.Lock()
	defer rl.mu.Unlock()

	now := time.Now()
	cutoff := now.Add(-rl.window)

	// Clean old entries and count valid requests
	var valid []time.Time
	if times, ok := rl.requests[key]; ok {
		for _, t := range times {
			if t.After(cutoff) {
				valid = append(valid, t)
			}
		}
	}

	if len(valid) >= rl.limit {
		return false
	}

	valid = append(valid, now)
	rl.requests[key] = valid
	return true
}

// AllowWithConfig checks if a request is allowed using specific config
func (rl *RateLimiter) AllowWithConfig(key string, config RateLimitConfig) bool {
	rl.mu.Lock()
	defer rl.mu.Unlock()

	now := time.Now()
	cutoff := now.Add(-config.Window)

	var valid []time.Time
	if times, ok := rl.requests[key]; ok {
		for _, t := range times {
			if t.After(cutoff) {
				valid = append(valid, t)
			}
		}
	}

	if len(valid) >= config.Limit {
		return false
	}

	valid = append(valid, now)
	rl.requests[key] = valid
	return true
}

// Remaining returns the number of requests remaining for the key
func (rl *RateLimiter) Remaining(key string) int {
	rl.mu.Lock()
	defer rl.mu.Unlock()

	now := time.Now()
	cutoff := now.Add(-rl.window)

	if times, ok := rl.requests[key]; ok {
		count := 0
		for _, t := range times {
			if t.After(cutoff) {
				count++
			}
		}
		if count >= rl.limit {
			return 0
		}
		return rl.limit - count
	}

	return rl.limit
}

// Reset clears all rate limit data for a key
func (rl *RateLimiter) Reset(key string) {
	rl.mu.Lock()
	defer rl.mu.Unlock()
	delete(rl.requests, key)
}

// ResetAll clears all rate limit data
func (rl *RateLimiter) ResetAll() {
	rl.mu.Lock()
	defer rl.mu.Unlock()
	rl.requests = make(map[string][]time.Time)
}

// DefaultRateLimiters returns pre-configured rate limiters for WhatsApp operations
func DefaultRateLimiters() map[string]*RateLimiter {
	return map[string]*RateLimiter{
		"send_message": NewRateLimiter(30, time.Minute),  // 30 messages/min
		"send_media":   NewRateLimiter(10, time.Minute),  // 10 media/min
		"get_messages": NewRateLimiter(60, time.Minute),  // 60 requests/min
		"get_chats":    NewRateLimiter(20, time.Minute),  // 20 requests/min
		"login":        NewRateLimiter(5, time.Minute),   // 5 login attempts/min
		"connect":      NewRateLimiter(10, time.Minute),  // 10 connect/min
		"mark_read":    NewRateLimiter(100, time.Minute), // 100 marks/min
		"get_state":    NewRateLimiter(60, time.Minute),  // 60 state checks/min
	}
}

// RateLimitMiddleware provides a simple way to enforce rate limits
type RateLimitMiddleware struct {
	limiters map[string]*RateLimiter
}

// NewRateLimitMiddleware creates a new middleware with default limiters
func NewRateLimitMiddleware() *RateLimitMiddleware {
	return &RateLimitMiddleware{
		limiters: DefaultRateLimiters(),
	}
}

// Check checks if an operation is allowed, returns error if rate limited
func (m *RateLimitMiddleware) Check(operation, identifier string) error {
	key := operation + ":" + identifier
	limiter, ok := m.limiters[operation]
	if !ok {
		return nil // No limit configured for this operation
	}

	if !limiter.Allow(key) {
		return ErrRateLimited
	}
	return nil
}

// ErrRateLimited is returned when rate limit is exceeded
var ErrRateLimited = &RateLimitError{}

type RateLimitError struct{}

func (e *RateLimitError) Error() string {
	return "rate limit exceeded"
}

func (e *RateLimitError) IsRateLimit() bool {
	return true
}

// IsRateLimitError checks if an error is a rate limit error
func IsRateLimitError(err error) bool {
	var rle *RateLimitError
	return errors.As(err, &rle)
}
