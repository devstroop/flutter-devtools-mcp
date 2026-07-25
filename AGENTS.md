# fdtools-mcp — Agent Guide

MCP server for Flutter UI automation via VM Service extensions.

## Stack

| Layer | Technology |
|-------|------------|
| **MCP protocol** | Dart, stdio JSON-RPC 2.0 |
| **VM Service client** | `package:vm_service` (WebSocket) |
| **Gesture injection** | `evaluate()` → `WidgetsBinding.handlePointerEvent()` |
| **Widget tree** | `ext.flutter.inspector.*` VM Service extensions |

## How It Works

1. A Flutter debug app is running (started by `flutter run --debug`)
2. The server connects to its VM Service URL via WebSocket
3. Tools read widget trees, inject gestures, capture screenshots, etc.
4. All interaction happens through the **single active connection** managed by `CurrentConnection`

## Connection Lifecycle

| Tool | What it does |
|---|---|
| `attach` | Manual: pass `vmServiceUrl` from `flutter run` output |
| `launch` | Start `flutter run --debug` and auto-connect |
| `status` | Check if currently connected |
| `disconnect` | Close connection and kill managed `flutter run` process |

### Auto-connect on startup

If the server is started with `--vm-service-url URL`, it auto-connects at startup. Otherwise it attempts to reconnect to previously active registry entries (most recent first), with a 5-second timeout per candidate.

## Tool Categories

### 🔌 Connection

| Tool | What it does |
|---|---|
| `attach` | Connect via VM Service URL |
| `launch` | Start `flutter run --debug` in a project directory and auto-connect |
| `disconnect` | Close connection, kill managed process |
| `status` | Check connection state |

### 🔍 Inspection

| Tool | What it does |
|---|---|
| `widget_tree` | Full widget tree as JSON (types, labels, keys, bounds, children) |
| `inspect` | Deep properties by nodeId or selector; optional `property` param returns a single value |

### 👆 Interaction

| Tool | What it does |
|---|---|
| `tap` | Tap (or long-press via `duration` param) widget by selector |
| `type_text` | Focus field and enter text |
| `scroll` | Scroll in a direction |
| `drag` | Drag-and-drop between widgets or by offset |
| `screenshot` | Capture PNG image |
| `navigate` | Push a named route or pop the current route via `action` param |

### ⏳ Waiting

| Tool | What it does |
|---|---|
| `wait_for` | Wait for widget condition (visible, exists, gone) |
| `wait_until_settlement` | Wait for animations/frame callbacks to complete |

### ⚙️ Development

| Tool | What it does |
|---|---|
| `hot_reload` | Apply code changes, preserve state |
| `hot_restart` | Full restart, reset state |

### 🎨 Theme & Platform

| Tool | What it does |
|---|---|
| `toggle_dark_mode` | Light/dark mode |

### 👁️ Vision / OCR

| Tool | What it does |
|---|---|
| `inspect_screen` | Full immersive screen inspection: screenshot + OCR + widget tree cross-referenced into a single unified element list with types, text, bounds, and click coordinates |
| `read_screen` | Screenshot + OCR — extract all visible text with bounding boxes and click coordinates |
| `find_text` | Search for text via OCR — returns matches with center coordinates (cx, cy) for clicking |
| `click_text` | Compound: screenshot → OCR → find text → tap at coordinates |

### ⚕️ Diagnostics

| Tool | What it does |
|---|---|
| `diagnose` | Run comprehensive diagnostics on the running Flutter app — widget tree health, app lifecycle, screen metrics, blank/stuck screen detection |

## Recommended Workflows

### 🚀 Quick start a Flutter app

```
1. attach(vmServiceUrl: "http://127.0.0.1:54321/abc123=/")
2. widget_tree()
   → See everything on screen

3. tap(selector: "semantics:Submit")
   → Interact with a widget

4. wait_until_settlement()
   → Let animations finish

5. screenshot()
   → Capture visual state
```

### 🔍 Manual connect (app already running)

```
1. User runs flutter run --debug in terminal
2. User copies the VM Service URL
3. attach(vmServiceUrl: "http://127.0.0.1:54321/abc123=/")
4. widget_tree() → inspect → interact
```

## Selectors

| Format | Example | Priority |
|---|---|---|
| `semantics:Label` | `semantics:Submit` | Best — stable across rebuilds |
| `key:value` | `key:submit_btn` | Good — uses widget keys |
| `text:Content` | `text:Submit` | OK — matches visible text |
| `index:Type:N` | `index:ElevatedButton:0` | Last resort |

Ambiguous matches return an error (never silent pick).

## Architecture

```
Flutter App (debug)
  └── VM Service WebSocket (ws://127.0.0.1:PORT/TOKEN=/ws)
        └── fdtools-mcp (Dart native binary)
              └── stdio JSON-RPC
                    └── AI Agent / MCP Client
```

- **Read**: `ext.flutter.inspector.*` extensions → widget tree → simplify for LLM
- **Act**: `evaluate()` → `WidgetsBinding.handlePointerEvent()` for taps, scrolls, text entry
- **Capture**: `_flutter.screenshot` → base64 PNG
- **Security**: localhost-only VM Service URLs required

## Development

```bash
dart test                          # Run unit tests
dart analyze lib/ bin/             # Static analysis
dart compile exe bin/server.dart   # Build native binary
```

See [doc/ARCHITECTURE.md](doc/ARCHITECTURE.md) for full internals.
