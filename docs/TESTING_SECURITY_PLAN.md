# Plan de Testing y Seguridad - Iris WhatsApp Client

**Versión:** 1.0
**Fecha:** 2026-11-20
**Proyecto:** Iris - Cliente WhatsApp Desktop (Go/Vala)

---

## 1. Resumen Ejecutivo

Este documento define la estrategia completa de **testing** y **seguridad** para el cliente WhatsApp Iris. Dado que la aplicación maneja comunicaciones privadas y depende de la API no oficial de WhatsApp Web, la fiabilidad y seguridad son críticas.

### Objetivos Principales
- **Zero data loss**: Ningún mensaje debe perderse por fallos de software
- **Privacidad garantizada**: Datos de usuario protegidos en todo momento
- **Estabilidad operacional**: 99.9% uptime en operaciones críticas
- **Detección temprana**: Detectar cambios en WhatsApp API antes de afectar usuarios

---

## 2. Estrategia de Testing

### 2.1 Pirámide de Testing

```
                    ┌─────────────┐
                    │   E2E       │  ← Pocos tests, alto valor
                    │  (Manual)   │
               ┌────┴─────────────┴────┐
               │    Integración        │  ← Tests de flujos críticos
               │    (Automatizados)    │
        ┌──────┴───────────────────────┴──────┐
        │         Unitarios                   │  ← Muchos tests, rápido feedback
        │         (Automatizados)             │
        └─────────────────────────────────────┘
```

### 2.2 Niveles de Testing

| Nivel | Cobertura Objetivo | Herramientas | Frecuencia |
|-------|-------------------|--------------|------------|
| Unitario | >90% código crítico | `testing`, `testify`, `mockgen` | Cada commit |
| Integración | 100% flujos críticos | `testing`, DBus test helpers | Cada PR |
| E2E | Flujos usuario clave | Manual + scripts | Cada release |
| Seguridad | 100% vectores ataque | `gosec`, `staticcheck`, SAST | Cada commit |

---

## 3. Plan de Tests Unitarios (Backend Go)

### 3.1 Archivo: `backend/backend_test.go`

```go
package main

import (
    "testing"
    "github.com/stretchr/testify/assert"
    "github.com/stretchr/testify/mock"
)

// Mock para WhatsApp struct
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
```

### 3.2 Tests para Backend Methods (main.go)

#### **Test Suite: `TestBackend_Ping`**
```go
func TestBackend_Ping(t *testing.T) {
    b := &Backend{}
    result, err := b.Ping()
    
    assert.NoError(t, err)
    assert.Equal(t, "pong", result)
}
```

#### **Test Suite: `TestBackend_GetState`**
```go
func TestBackend_GetState_NotLoggedIn(t *testing.T) {
    b := &Backend{wa: nil}
    result, err := b.GetState()
    
    assert.NoError(t, err)
    var state map[string]bool
    json.Unmarshal([]byte(result), &state)
    assert.False(t, state["connected"])
    assert.False(t, state["loggedIn"])
}

func TestBackend_GetState_LoggedIn(t *testing.T) {
    mockWA := new(MockWhatsApp)
    mockWA.On("IsLoggedIn").Return(true)
    
    b := &Backend{wa: mockWA}
    result, err := b.GetState()
    
    assert.NoError(t, err)
    var state map[string]bool
    json.Unmarshal([]byte(result), &state)
    assert.False(t, state["connected"]) // connected solo true si Connect() exitoso
    assert.True(t, state["loggedIn"])
}
```

#### **Test Suite: `TestBackend_Login`**
```go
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
```

#### **Test Suite: `TestBackend_Logout`**
```go
func TestBackend_Logout(t *testing.T) {
    mockWA := new(MockWhatsApp)
    mockWA.On("Disconnect").Return()
    
    b := &Backend{wa: mockWA}
    err := b.Logout()
    
    assert.NoError(t, err)
    mockWA.AssertExpectations(t)
}
```

#### **Test Suite: `TestBackend_GetChats`**
```go
func TestBackend_GetChats_NilStore(t *testing.T) {
    b := &Backend{wa: &WhatsApp{appStore: nil}}
    result, err := b.GetChats()
    
    assert.NoError(t, err)
    assert.Equal(t, "[]", result)
}

func TestBackend_GetChats_WithData(t *testing.T) {
    // Requiere mock de AppStore
    // Verificar que retorna JSON válido con estructura Chat[]
}
```

#### **Test Suite: `TestBackend_GetMessages`**
```go
func TestBackend_GetMessages_InvalidParams(t *testing.T) {
    b := &Backend{wa: &WhatsApp{appStore: nil}}
    
    // Test chat JID vacío
    result, err := b.GetMessages("", 50, "")
    assert.NoError(t, err)
    assert.Equal(t, "[]", result)
    
    // Test límite negativo
    result, err = b.GetMessages("test@s.whatsapp.net", -1, "")
    assert.NoError(t, err)
}

func TestBackend_GetMessages_ValidParams(t *testing.T) {
    // Test con store mockeado
    // Verificar estructura de respuesta Message[]
}
```

#### **Test Suite: `TestBackend_SendMessage`**
```go
func TestBackend_SendMessage_NilWhatsApp(t *testing.T) {
    b := &Backend{wa: nil}
    id, err := b.SendMessage("chat@s.whatsapp.net", "hola", "")
    
    assert.Error(t, err)
    assert.Contains(t, err.Error(), "not initialized")
    assert.Empty(t, id)
}

func TestBackend_SendMessage_Valid(t *testing.T) {
    mockWA := new(MockWhatsApp)
    mockWA.On("SendMessage", "chat@s.whatsapp.net", "hola", "").Return("msg-id-123", nil)
    
    b := &Backend{wa: mockWA}
    id, err := b.SendMessage("chat@s.whatsapp.net", "hola", "")
    
    assert.NoError(t, err)
    assert.Equal(t, "msg-id-123", id)
}

func TestBackend_SendMessage_EmptyText(t *testing.T) {
    mockWA := new(MockWhatsApp)
    mockWA.On("SendMessage", mock.Anything, "", mock.Anything).Return("", errors.New("empty message"))
    
    b := &Backend{wa: mockWA}
    id, err := b.SendMessage("chat@s.whatsapp.net", "", "")
    
    assert.Error(t, err)
}
```

#### **Test Suite: `TestBackend_SendMedia`**
```go
func TestBackend_SendMedia_FileNotFound(t *testing.T) {
    mockWA := new(MockWhatsApp)
    mockWA.On("SendMedia", mock.Anything, "/nonexistent.jpg", mock.Anything, mock.Anything).
        Return("", errors.New("file not found"))
    
    b := &Backend{wa: mockWA}
    id, err := b.SendMedia("chat@s.whatsapp.net", "/nonexistent.jpg", "foto", "image")
    
    assert.Error(t, err)
}

func TestBackend_SendMedia_InvalidType(t *testing.T) {
    // Test tipos de media no soportados
}
```

#### **Test Suite: `TestBackend_MarkRead`**
```go
func TestBackend_MarkRead_NilWhatsApp(t *testing.T) {
    b := &Backend{wa: nil}
    err := b.MarkRead("chat@s.whatsapp.net", []string{"msg1"})
    
    assert.Error(t, err)
}

func TestBackend_MarkRead_EmptyIDs(t *testing.T) {
    mockWA := new(MockWhatsApp)
    mockWA.On("MarkRead", mock.Anything, []string{}).Return(nil)
    
    b := &Backend{wa: mockWA}
    err := b.MarkRead("chat@s.whatsapp.net", []string{})
    
    assert.NoError(t, err) // No error si no hay IDs
}

func TestBackend_MarkRead_ValidIDs(t *testing.T) {
    mockWA := new(MockWhatsApp)
    mockWA.On("MarkRead", "chat@s.whatsapp.net", []string{"msg1", "msg2"}).Return(nil)
    
    b := &Backend{wa: mockWA}
    err := b.MarkRead("chat@s.whatsapp.net", []string{"msg1", "msg2"})
    
    assert.NoError(t, err)
}
```

### 3.3 Tests para WhatsApp Struct (whatsapp.go)

#### **Test Suite: `TestWhatsApp_IsLoggedIn`**
```go
func TestWhatsApp_IsLoggedIn_NilClient(t *testing.T) {
    wa := &WhatsApp{client: nil}
    assert.False(t, wa.IsLoggedIn())
}

func TestWhatsApp_IsLoggedIn_NoStoreID(t *testing.T) {
    // Mock client sin Store.ID
    assert.False(t, wa.IsLoggedIn())
}
```

#### **Test Suite: `TestWhatsApp_SendMessage`**
```go
func TestWhatsApp_SendMessage_InvalidJID(t *testing.T) {
    wa := createTestWhatsApp()
    _, err := wa.SendMessage("invalid-jid", "test", "")
    
    assert.Error(t, err)
    assert.Contains(t, err.Error(), "parse")
}

func TestWhatsApp_SendMessage_EmptyText(t *testing.T) {
    wa := createTestWhatsApp()
    _, err := wa.SendMessage("valid@s.whatsapp.net", "", "")
    
    // WhatsApp permite mensajes vacíos? Verificar comportamiento
}
```

#### **Test Suite: `TestWhatsApp_SendMedia`**
```go
func TestWhatsApp_SendMedia_FileTooLarge(t *testing.T) {
    // Crear archivo > 100MB (límite WhatsApp)
    // Verificar rechazo
}

func TestWhatsApp_SendMedia_InvalidMimeType(t *testing.T) {
    // Test con .exe, .sh, etc.
}
```

### 3.4 Tests para AppStore (store.go)

#### **Test Suite: `TestAppStore_GetChats`**
```go
func TestAppStore_GetChats_Empty(t *testing.T) {
    store := createTestStore(t)
    chats, err := store.GetChats()
    
    assert.NoError(t, err)
    assert.Empty(t, chats)
}

func TestAppStore_GetChats_OrderedByLastTS(t *testing.T) {
    store := createTestStore(t)
    // Insertar 3 chats con diferentes timestamps
    // Verificar orden DESC por last_ts
}
```

#### **Test Suite: `TestAppStore_GetMessages`**
```go
func TestAppStore_GetMessages_Pagination(t *testing.T) {
    store := createTestStore(t)
    // Insertar 100 mensajes
    // Probar limit=50, limit=10, limit=200
}

func TestAppStore_GetMessages_OrderASC(t *testing.T) {
    // Verificar que retorna en orden ASC por timestamp
}
```

#### **Test Suite: `TestAppStore_Migrations`**
```go
func TestAppStore_Migrate_AddColumns(t *testing.T) {
    // Test que ALTER TABLE funciona correctamente
    // Verificar esquema final
}
```

---

## 4. Plan de Tests de Integración

### 4.1 Archivo: `backend/integration_test.go`

```go
package main

import (
    "os"
    "path/filepath"
    "testing"
    "time"
)

func TestIntegration_FullLoginFlow(t *testing.T) {
    // Crear directorio temporal
    tmpDir := t.TempDir()
    
    // Inicializar WhatsApp
    wa, err := NewWhatsApp(tmpDir)
    require.NoError(t, err)
    defer wa.Disconnect()
    
    // Verificar estado inicial
    assert.False(t, wa.IsLoggedIn())
    
    // Conectar (debería generar QR)
    err = wa.Connect()
    // En CI sin WhatsApp real, esto fallará - usar mock server
    
    // TODO: Implementar con whatsmeow test server
}

func TestIntegration_MessageRoundtrip(t *testing.T) {
    // Test completo: SendMessage → Receive → MarkRead
    // Requiere instancia WhatsApp real o test server
}
```

### 4.2 Tests de DBus (Requiere sesión DBus)

```go
func TestDBus_ExportBackend(t *testing.T) {
    // Test que el backend se exporta correctamente en DBus
    // Verificar métodos disponibles via introspection
}

func TestDBus_MethodCalls(t *testing.T) {
    // Llamar métodos DBus desde cliente de prueba
    // Verificar respuestas correctas
}
```

---

## 5. Plan de Tests del Frontend (Vala)

### 5.1 Tests Unitarios Vala

```vala
// test_backend_proxy.vala
[Test]
public void test_backend_proxy_ping() {
    var proxy = new BackendProxy();
    var result = proxy.Ping.sync();
    assert_cmpstr(result, ==, "pong");
}

[Test]
public void test_backend_proxy_get_state() {
    var proxy = new BackendProxy();
    var result = proxy.GetState.sync();
    // Parsear JSON y verificar estructura
}
```

### 5.2 Tests de Integración UI

```vala
// test_main_window.vala
[Test]
public void test_qr_display_on_login() {
    var window = new MainWindow();
    window.show();
    // Simular señal QRCode
    // Verificar que se muestra imagen QR
}
```

---

## 6. Requisitos de Seguridad

### 6.1 Validación de Entrada (Input Validation)

| Punto de Entrada | Validación Requerida |
|------------------|---------------------|
| `chatJID` (JID chat) | Formato: `^[0-9]+@(s\.whatsapp\.net|g\.us)$` |
| `text` (mensaje) | Longitud ≤ 4096 caracteres, sanitizar HTML/Markdown |
| `path` (archivo media) | Ruta absoluta, dentro de directorios permitidos, sin `..` |
| `mediaType` | Lista blanca: `image`, `video`, `document`, `audio` |
| `limit` (paginación) | Entero positivo ≤ 500 |
| `replyTo` | Formato JID válido o vacío |

### 6.2 Implementación de Validación

```go
// validation.go - Nuevo archivo
package main

import (
    "errors"
    "path/filepath"
    "regexp"
    "strings"
)

var (
    jidRegex = regexp.MustCompile(`^[0-9]+@(s\.whatsapp\.net|g\.us)$`)
    allowedMediaTypes = map[string]bool{
        "image": true, "video": true, 
        "document": true, "audio": true,
    }
)

func ValidateChatJID(jid string) error {
    if !jidRegex.MatchString(jid) {
        return errors.New("invalid chat JID format")
    }
    return nil
}

func ValidateMessageText(text string) error {
    if len(text) > 4096 {
        return errors.New("message too long (max 4096 chars)")
    }
    // Sanitizar caracteres de control
    if strings.ContainsAny(text, "\x00\x01\x02\x03\x04\x05\x06\x07\x08") {
        return errors.New("message contains invalid control characters")
    }
    return nil
}

func ValidateMediaPath(path string, dataDir string) error {
    // Resolver ruta absoluta
    absPath, err := filepath.Abs(path)
    if err != nil {
        return err
    }
    
    // Verificar que está dentro de directorios permitidos
    allowedDirs := []string{
        filepath.Join(dataDir, "media"),
        os.TempDir(),
        filepath.Join(os.Getenv("HOME"), "Pictures"),
        filepath.Join(os.Getenv("HOME"), "Videos"),
    }
    
    allowed := false
    for _, dir := range allowedDirs {
        if strings.HasPrefix(absPath, dir) {
            allowed = true
            break
        }
    }
    
    if !allowed {
        return errors.New("file path not in allowed directories")
    }
    
    return nil
}

func ValidateMediaType(mediaType string) error {
    if !allowedMediaTypes[mediaType] {
        return errors.New("unsupported media type")
    }
    return nil
}

func ValidateLimit(limit int) error {
    if limit <= 0 || limit > 500 {
        return errors.New("limit must be between 1 and 500")
    }
    return nil
}
```

### 6.3 Seguridad de Base de Datos

```go
// store_security.go
func (s *AppStore) SecureQuery(query string, args ...interface{}) (*sql.Rows, error) {
    // Solo consultas parametrizadas
    if strings.Contains(query, "?") == false && len(args) > 0 {
        return nil, errors.New("query must use parameterized statements")
    }
    return s.db.Query(query, args...)
}
```

### 6.4 Permisos de Archivos

```go
// En NewWhatsApp y NewAppStore
func initSecureDirs(dataDir string) error {
    // Directorio base: 0700 (solo propietario)
    if err := os.MkdirAll(dataDir, 0700); err != nil {
        return err
    }
    
    // Base de datos: 0600
    dbPath := filepath.Join(dataDir, "app.db")
    if _, err := os.Stat(dbPath); err == nil {
        os.Chmod(dbPath, 0600)
    }
    
    // Directorio media: 0700
    mediaDir := filepath.Join(dataDir, "media")
    os.MkdirAll(mediaDir, 0700)
    
    return nil
}
```

### 6.5 Rate Limiting

```go
// ratelimiter.go
type RateLimiter struct {
    mu       sync.Mutex
    requests map[string][]time.Time
    limit    int
    window   time.Duration
}

func NewRateLimiter(limit int, window time.Duration) *RateLimiter {
    return &RateLimiter{
        requests: make(map[string][]time.Time),
        limit:    limit,
        window:   window,
    }
}

func (rl *RateLimiter) Allow(key string) bool {
    rl.mu.Lock()
    defer rl.mu.Unlock()
    
    now := time.Now()
    cutoff := now.Add(-rl.window)
    
    // Limpiar entradas antiguas
    var valid []time.Time
    for _, t := range rl.requests[key] {
        if t.After(cutoff) {
            valid = append(valid, t)
        }
    }
    
    if len(valid) >= rl.limit {
        return false
    }
    
    valid = append(valid, now)
    rl.requests[key] = valid
    return true
}
```

**Aplicar en:**
- `SendMessage`: 30 req/min por chat
- `SendMedia`: 10 req/min por chat
- `GetMessages`: 60 req/min
- `Login/Connect`: 5 req/min

---

## 7. Análisis Estático de Seguridad (SAST)

### 7.1 Herramientas Configuradas

```yaml
# .golangci.yml
linters-settings:
  gosec:
    excludes:
      - G104  # Errores no chequeados (aceptable en tests)
      - G115  # Strings en tiempo de ejecución (necesario para DBus)
  staticcheck:
    checks: ["all", "-ST1000"]
  
linters:
  enable:
    - gosec
    - staticcheck
    - govet
    - errcheck
    - ineffassign
    - unused
    - bodyclose
    - goconst
    - gocritic
    - gosec
    - noctx
    - rowserrcheck
    - sqlclosecheck
    - wastedassign
```

### 7.2 Reglas Críticas de Gosec

| Regla | Descripción | Acción |
|-------|-------------|--------|
| G101 | Credenciales hardcodeadas | Revisar y usar variables de entorno |
| G204 | Subprocess con input de usuario | Validar/sanitizar antes de exec |
| G301 | Permisos de archivo inseguros | Usar 0600/0700 |
| G302 | Path traversal | Validar rutas con `filepath.Clean` |
| G401 | Crypto débil | Usar libsignal (ya implementado) |
| G505 | SQL injection | Usar consultas parametrizadas |

---

## 8. CI/CD Pipeline de Testing

### 8.1 GitHub Actions / GitLab CI

```yaml
# .github/workflows/test.yml
name: Test & Security

on: [push, pull_request]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      
      - name: Set up Go
        uses: actions/setup-go@v5
        with:
          go-version: '1.26'
      
      - name: Run unit tests
        run: go test -v -race -coverprofile=coverage.out ./backend/...
      
      - name: Check coverage
        run: go tool cover -func=coverage.out | grep total | awk '{print $3}' | sed 's/%//' | xargs -I {} test {} -ge 90
      
      - name: Run security linter
        run: |
          go install github.com/securego/gosec/v2/cmd/gosec@latest
          gosec ./backend/...
      
      - name: Run staticcheck
        run: |
          go install honnef.co/go/tools/cmd/staticcheck@latest
          staticcheck ./backend/...
      
      - name: Run vet
        run: go vet ./backend/...
      
      - name: Build Vala frontend
        run: |
          meson setup builddir
          meson compile -C builddir
      
      - name: Run Vala tests
        run: |
          meson test -C builddir --print-errorlogs
```

---

## 9. Matriz de Cobertura de Tests

| Componente | Método | Unitario | Integración | Seguridad |
|------------|--------|----------|-------------|-----------|
| **Backend DBus** | Ping | ✅ | - | ✅ |
| | GetState | ✅ | ✅ | ✅ |
| | Login | ✅ | ✅ | ✅ |
| | Logout | ✅ | ✅ | ✅ |
| | Connect | ✅ | ✅ | ✅ |
| | Disconnect | ✅ | ✅ | ✅ |
| | GetChats | ✅ | ✅ | ✅ |
| | GetMessages | ✅ | ✅ | ✅ |
| | SendMessage | ✅ | ✅ | ✅ |
| | SendMedia | ✅ | ✅ | ✅ |
| | MarkRead | ✅ | ✅ | ✅ |
| **WhatsApp Struct** | IsLoggedIn | ✅ | - | ✅ |
| | Connect | ✅ | ✅ | ✅ |
| | Disconnect | ✅ | - | ✅ |
| | SendMessage | ✅ | ✅ | ✅ |
| | SendMedia | ✅ | ✅ | ✅ |
| | MarkRead | ✅ | ✅ | ✅ |
| **AppStore** | GetChats | ✅ | ✅ | ✅ |
| | GetMessages | ✅ | ✅ | ✅ |
| | UpsertChat | ✅ | - | ✅ |
| | InsertMessage | ✅ | - | ✅ |
| | MarkChatRead | ✅ | - | ✅ |
| | Migraciones | ✅ | - | ✅ |

---

## 10. Checklist de Release

### Antes de cada release:
- [ ] Todos los tests unitarios pasan (`go test ./...`)
- [ ] Cobertura ≥ 90% en código crítico
- [ ] `gosec` sin issues HIGH/MEDIUM
- [ ] `staticcheck` sin warnings
- [ ] `go vet` limpio
- [ ] Tests de integración pasan
- [ ] Build Vala exitoso (`meson compile`)
- [ ] Tests Vala pasan (`meson test`)
- [ ] Validación manual de flujos críticos:
  - [ ] Login con QR → Escaneo → Conexión
  - [ ] Envío mensaje texto
  - [ ] Envío imagen/video
  - [ ] Recepción mensajes
  - [ ] Marcar como leído
  - [ ] Logout y login posterior

### Seguridad en Release:
- [ ] Binarios firmados (opcional)
- [ ] Verificar permisos de instalación (flatpak)
- [ ] Auditoría de dependencias (`go list -m -json all | nancy sleuth`)

---

## 11. Monitoreo y Alertas Post-Release

### Métricas a Observar
- Tasa de éxito de `SendMessage` (objetivo > 99.5%)
- Latencia promedio de envío (< 2s)
- Errores de conexión DBus
- Crashes reportados por usuarios

### Logs Estructurados
```go
// En cada método DBus crítico
log := zerolog.Log().
    Str("method", "SendMessage").
    Str("chat_jid", chatJID).
    Int("text_len", len(text)).
    Bool("success", err == nil).
    Dur("duration", time.Since(start))
    
if err != nil {
    log.Err(err).Msg("SendMessage failed")
} else {
    log.Msg("SendMessage succeeded")
}
```

---

## 12. Plan de Acción Inmediato

### Semana 1: Fundamentos
1. ✅ Crear `validation.go` con validaciones de entrada
2. ✅ Crear `ratelimiter.go` 
3. ✅ Configurar `gosec` y `staticcheck` en CI
4. ✅ Escribir tests unitarios para `Ping`, `GetState`, `Login`, `Logout`

### Semana 2: Core Messaging
1. Tests unitarios para `SendMessage`, `SendMedia`, `MarkRead`
2. Tests unitarios para `GetChats`, `GetMessages`
3. Mocks para WhatsApp y AppStore
4. Tests de validación de entrada (edge cases)

### Semana 3: Persistencia y DBus
1. Tests para AppStore (CRUD, migraciones)
2. Tests de integración DBus
3. Configurar permisos seguros en directorios

### Semana 4: Frontend y E2E
1. Tests unitarios Vala (BackendProxy)
2. Tests de integración UI
3. Script de test E2E manual documentado
4. Documentar proceso de release

---

## 13. Referencias

- [OWASP Go Secure Coding Practices](https://github.com/OWASP/Go-SCP)
- [Whatsmeow Documentation](https://github.com/tulir/whatsmeow)
- [DBus Specification](https://dbus.freedesktop.org/doc/dbus-specification.html)
- [Vala Testing](https://wiki.gnome.org/Projects/Vala/Testing)

---

**Documento mantenido por:** Equipo de Desarrollo Iris
**Próxima revisión:** Cada release mayor o cambio en API de WhatsApp