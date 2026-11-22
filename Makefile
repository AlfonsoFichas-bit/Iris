# Makefile for Iris WhatsApp Client
# Usage: make <target>

.PHONY: help test test-backend test-frontend lint security build clean coverage

# Default target
help:
	@echo "Iris WhatsApp Client - Development Commands"
	@echo ""
	@echo "Testing:"
	@echo "  make test              - Run all tests (backend + frontend)"
	@echo "  make test-backend      - Run Go backend tests with coverage"
	@echo "  make test-frontend     - Run Vala frontend tests"
	@echo "  make test-integration  - Run integration tests (requires DBus)"
	@echo "  make coverage          - Generate and view coverage report"
	@echo ""
	@echo "Code Quality:"
	@echo "  make lint              - Run golangci-lint on backend"
	@echo "  make vet               - Run go vet"
	@echo "  make fmt               - Format Go code"
	@echo "  make security          - Run security scanners (gosec, govulncheck)"
	@echo ""
	@echo "Building:"
	@echo "  make build-backend     - Build Go backend binary"
	@echo "  make build-frontend    - Build Vala frontend with meson"
	@echo "  make build             - Build everything"
	@echo "  make build-flatpak     - Build and install Flatpak bundle"
	@echo ""
	@echo "Development:"
	@echo "  make run-backend       - Run backend in development mode"
	@echo "  make run-frontend      - Run frontend from build directory"
	@echo "  make run-flatpak       - Run installed Flatpak app"
	@echo "  make dev               - Run both backend and frontend"
	@echo ""
	@echo "Maintenance:"
	@echo "  make clean             - Clean build artifacts"
	@echo "  make deps              - Download Go dependencies"
	@echo "  make update-deps       - Update Go dependencies"
	@echo "  make generate          - Generate mocks and code"

# =============================================================================
# TESTING
# =============================================================================

test: test-backend test-frontend

test-backend:
	@echo "Running backend tests..."
	cd backend && go test -v -race -coverprofile=coverage.out -covermode=atomic ./...

test-backend-verbose:
	@echo "Running backend tests (verbose)..."
	cd backend && go test -v -race -count=1 ./...

test-frontend:
	@echo "Running frontend tests..."
	cd frontend && meson test -C builddir --print-errorlogs

test-integration:
	@echo "Running integration tests..."
	export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus"
	dbus-daemon --session --address=$$DBUS_SESSION_BUS_ADDRESS --nofork --print-address=1 &
	sleep 2
	cd backend && go test -v -tags=integration -run TestIntegration ./... -timeout 2m

coverage:
	@echo "Generating coverage report..."
	cd backend && go test -race -coverprofile=coverage.out -covermode=atomic ./...
	go tool cover -html=backend/coverage.out -o backend/coverage.html
	@echo "Coverage report: backend/coverage.html"
	@go tool cover -func=backend/coverage.out | grep total

# =============================================================================
# CODE QUALITY
# =============================================================================

lint:
	@echo "Running golangci-lint..."
	golangci-lint run --config=.golangci.yml ./backend/...

vet:
	@echo "Running go vet..."
	cd backend && go vet ./...

fmt:
	@echo "Formatting Go code..."
	cd backend && gofmt -w .
	cd backend && goimports -w .

security:
	@echo "Running security scans..."
	@echo "--- gosec ---"
	gosec ./backend/...
	@echo "--- govulncheck ---"
	govulncheck ./backend/...

# =============================================================================
# BUILDING
# =============================================================================

build: build-backend build-frontend

build-backend:
	@echo "Building backend..."
	cd backend && go build -o ../build/iris-backend .

build-frontend:
	@echo "Building frontend..."
	cd frontend && meson setup builddir --buildtype=release
	cd frontend && meson compile -C builddir

build-debug:
	@echo "Building debug versions..."
	cd backend && go build -gcflags="all=-N -l" -o ../build/iris-backend-debug .
	cd frontend && meson setup builddir-debug --buildtype=debug
	cd frontend && meson compile -C builddir-debug

build-flatpak:
	@echo "Building and installing Flatpak..."
	flatpak run org.flatpak.Builder --user --install --force-clean builddir com.iris.App.yml

# =============================================================================
# DEVELOPMENT
# =============================================================================

run-backend: build-backend
	@killall iris-backend 2>/dev/null || true
	@flatpak kill com.iris.App 2>/dev/null || true
	@echo "Starting backend..."
	./build/iris-backend

run-frontend: build-frontend
	@echo "Starting frontend..."
	cd frontend && ./builddir/iris

run-flatpak:
	@echo "Starting Flatpak..."
	flatpak run com.iris.App

dev: build
	@echo "Starting development environment..."
	@killall -9 iris-backend 2>/dev/null || true
	@flatpak kill com.iris.App 2>/dev/null || true
	@echo "Backend will run in background, frontend in foreground"
	@./build/iris-backend & \
	BACKEND_PID=$$!; \
	trap "kill -9 $$BACKEND_PID 2>/dev/null || true" EXIT INT TERM; \
	(cd frontend && ./builddir/iris); \
	kill -9 $$BACKEND_PID 2>/dev/null || true

# =============================================================================
# MAINTENANCE
# =============================================================================

clean:
	@echo "Cleaning build artifacts..."
	rm -rf build/
	cd backend && go clean -cache -testcache -modcache
	cd frontend && rm -rf builddir builddir-debug
	rm -f backend/coverage.out backend/coverage.html

deps:
	@echo "Downloading dependencies..."
	cd backend && go mod download
	cd backend && go mod tidy

update-deps:
	@echo "Updating dependencies..."
	cd backend && go get -u ./...
	cd backend && go mod tidy

generate:
	@echo "Generating code..."
	cd backend && go generate ./...

# Install development tools
install-tools:
	@echo "Installing development tools..."
	go install github.com/golangci/golangci-lint/cmd/golangci-lint@latest
	go install github.com/securego/gosec/v2/cmd/gosec@latest
	go install golang.org/x/vuln/cmd/govulncheck@latest
	go install github.com/vektra/mockery/v2@latest
	go install golang.org/x/tools/cmd/goimports@latest

# Generate mocks for testing
generate-mocks:
	@echo "Generating mocks..."
	cd backend && mockery --name=WhatsApp --output=./mocks --outpkg=mocks
	cd backend && mockery --name=AppStore --output=./mocks --outpkg=mocks

# =============================================================================
# RELEASE
# =============================================================================

release-check: test lint security build
	@echo "Release checks passed!"

version:
	@echo "Current version from git tags:"
	git describe --tags --always --dirty

# =============================================================================
# DOCKER (optional)
# =============================================================================

docker-build:
	docker build -t iris-whatsapp:latest .

docker-run:
	docker run --rm -it \
		-v $$HOME/.local/share/iris:/root/.local/share/iris \
		-v /run/dbus:/run/dbus \
		--network host \
		iris-whatsapp:latest

# =============================================================================
# HELPERS
# =============================================================================

check-all: test lint security build
	@echo "All checks passed!"

watch-test:
	@echo "Watching for changes and running tests..."
	# Requires: go install github.com/cosmtrek/air@latest
	cd backend && air -c .air.toml

# Print all targets
list-targets:
	@$(MAKE) -pRrq -f $(lastword $(MAKEFILE_LIST)) : 2>/dev/null | awk -v RS= -F: '/^# File/,/^# Finished Make data base/ {if ($$1 !~ "^[#.]") {print $$1}}' | sort | egrep -v -e '^[^[:alnum:]]' -e '^$@$$'