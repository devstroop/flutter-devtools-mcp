# fdtools — Flutter DevTools MCP Server

An MCP server for inspecting, interacting with, and diagnosing a running Flutter debug app via its Dart VM Service URL.

No app start/stop process management, no arbitrary Dart `evaluate`, and no external OCR binaries — just connect to a running Flutter app and drive/diagnose it reliably.

## Quick Start

1. Run your Flutter app in debug mode and copy the Dart VM Service URL from the terminal output:
   ```bash
   flutter run --debug
   ```
2. Start the MCP server (optionally auto-attaching at startup):
   ```bash
   dart run bin/server.dart
   # or auto-attach:
   dart run bin/server.dart --vm-service-url <VM_SERVICE_URL>
   ```
3. Or attach from your MCP client at runtime:
   ```
   attach(vmServiceUrl: "<VM_SERVICE_URL>")
   ```
   `http://` and `https://` URLs are automatically normalized to `ws://`/`wss://` with `/ws`.

## Tools (17)

### Connection (3)
- `attach` — Connect to a running Flutter debug app via its VM Service URL.
- `disconnect` — Close the active VM Service connection.
- `status` — Check whether the server is currently connected.

### Observe & Diagnose (4)
- `screenshot` — Capture the current screen as a native MCP PNG image (`image/png`).
- `widget_tree` — Returns a compact list of visible interactive and text widgets with global logical bounds `[x, y, w, h]` by default (`full: false`), or the complete simplified widget tree with inspector node IDs (`full: true`).
- `inspect` — Read detailed properties for a single widget by `selector` or `nodeId` (with optional `property` filter).
- `diagnose` — Reports captured `Flutter.Error` runtime exceptions (including `RenderFlex` overflows), `ErrorWidget` instances in the tree, blank `Scaffold`s, app lifecycle state, and screen metrics. Supports `clearErrors: true`.

### Interact (5)
- `tap` — Tap or long-press (`duration` in ms) by widget `selector` **or** logical `(x, y)` coordinates.
- `type_text` — Focus a text field by `selector` and enter text.
- `scroll` — Scroll a scrollable widget (`up`, `down`, `left`, `right`).
- `drag` — Drag from a widget `selector` to `targetSelector` or by relative `(dx, dy)` offsets (for bottom sheets, sliders, pull-to-refresh).
- `back` — Pop the top-most route/dialog on the active Flutter `Navigator`.

### Wait & Dev (5)
- `wait_for` — Wait for a widget matching a selector to appear (or disappear).
- `wait_until_settlement` — Wait for animations and frame scheduling to settle.
- `hot_reload` — Trigger Flutter hot reload and refresh isolate state.
- `hot_restart` — Trigger Flutter hot restart and refresh isolate state.
- `toggle_dark_mode` — Toggle light/dark `platformBrightnessOverride` without navigating Settings.

## Development

```bash
dart analyze lib/ bin/ test/
dart test
```
