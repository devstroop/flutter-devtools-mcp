# flutter-devtools-mcp — Known Issues & Technical Debt

---

## ✅ Resolved

| # | Issue | Fix | Date |
|---|---|---|---|
| TD3 | **TraceLog abstraction removed** — `trace.dart` + structured tracing was dead weight (produced data no tool consumed). Replaced with direct `_log.fine()` calls in error paths. 22 tool files cleaned up. | [`trace.dart` deleted, all imports + calls removed] | 2026-07-18 |
| R1 | **get_errors simplified** — Removed event stream subscription, 300ms heuristic, `streamListen('Extension')`, and `FlutterError.resetErrorCount()` evaluate call. Now just calls `ext.flutter.inspector.getErrorInfo` directly. | [`lib/src/tools/get_errors.dart` rewritten] | 2026-07-18 |
| R2 | **TraceLog test group removed** from integration tests. | [`test/integration_test.dart` cleaned up] | 2026-07-18 |
| R3 | **Tool overgrowth trimmed** — Removed registry persistence, actionability pre-checks, getBounds fallback, and 7 fringe tools. Kept deprecated aliases for BC. Net: 27 registrations, all infrastructure simplified. | Multiple files | 2026-07-24 |

---

## 🔴 Bugs Found via MCP Testing (WorxVPN audit session)

### B1. `screenshot` response format prevents reliable parsing

When `_mcp_content_type: 'image'` is set, `mcp_transport.dart` wraps the response
as `content: [{type: 'image', data: '...', mimeType: 'image/png'}]`. When the flag
is NOT set, the response is `content: [{type: 'text', text: '{"data":"...",...}'}]`.
Tools that call `screenshotImpl` and expect to set `_mcp_content_type` may miss it,
causing inconsistent response shapes across different callers.

**Found in**: Manual testing with WorxVPN — had to try 3 different parsing paths
to extract base64 PNG data from the response.

**Fix**: Ensure all `screenshot` callers set `result['_mcp_content_type'] = 'image'`
before returning, or move the flag into `screenshotImpl` itself.

**Files**: `lib/src/tools/screenshot.dart`, `lib/src/mcp_transport.dart:136-146`

**Priority**: 🔴 High — breaks programmatic screenshot consumers.

---

### B2. `text:Connect` ambiguous — 2 matches blocks navigation

WorxVPN's NavigationRail has a "Connect" nav item, and ConnectionScreen has HTML-like
text "Connect" in its content. Selecting `text:Connect` always fails with
`SelectorError: Ambiguous: 2 nodes match`. The agent cannot navigate back to the
Connection tab without guessing `index:Text:0` or `index:Text:1`.

**Fix**: Add context-aware selector priority: prefer NavigationRail destinations
over body content, or detect ambiguous navigation matches and hint at index-based
selectors in the error message.

**Files**: `lib/src/selectors.dart`

**Priority**: 🟡 Medium — workaround exists (index:Text:N) but breaks agent flows.

---

### B3. Bounds resolution timeouts on deep trees (fixed)

Tap actionability checks caused false timeouts. Removed actionability pre-flight
entirely — now just resolves bounds and executes. The retry loop in `tap()` handles
transient failures.

**Priority**: ✅ Fixed by removing `checkActionability()`.

---

### B4. Response envelope inconsistency across tools

| Tool | Content format |
|---|---|
| `widget_tree` | `content[0].text` → JSON → direct tree data |

**Fix**: Standardise: all tools should return direct JSON in `content[0].text`
(no nested content wrapper).

**Files**: `lib/src/mcp_transport.dart:125-165`

**Priority**: 🟢 Low — cosmetic but increases integration complexity.

---

## 🟡 Technical Debt

### TD1. No unit tests for connection lifecycle

| Module | Lines of logic | Test coverage |
|---|---|---|
| `lib/src/current_connection.dart` | ~40 | ❌ |
| `lib/src/managed_run.dart` | ~120 | ❌ |

**Risk:** These are correctness-critical paths (connection lifecycle, process
management) with zero automated regression coverage.

**Priority:** Medium — should be addressed before v1.1.

---

### TD2. Token leaked in `connection.dart` log if logging level is lowered

The `Connection` logger in `lib/src/connection.dart` writes `_log.info('Connecting to ${maskUrlToken(vmServiceUrl)}')` with a masked URL.
However, `maskUrlToken` returns the raw URL if `Uri.tryParse` fails (edge case).
All other `_log.fine()` calls in the same file use unmasked URLs.

**Fix:** Ensure all log entries covering VM Service URLs go through `maskUrlToken`.

**Priority:** Low — `FINE` level logs are filtered out by the root handler.
