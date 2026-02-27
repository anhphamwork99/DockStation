# Changelog

All notable changes to Dock Station will be documented in this file.

## [v1.3.0] — 2026-02-27

### 🎨 Visual Refresh & Appearance

#### New Features
- **New App Icon** — Redesigned 3D-style icon with high contrast, optimized for macOS squircle mask across all sizes (16×16 to 512×512@2x)
- **Appearance Mode** — Choose between System, Light, or Dark theme in Settings; preference persists across launches
- **Accent Color** — Brand coral (#FF6B4A) set as system accent color for consistent tinting across controls

#### Improvements
- **Pin instead of Bookmark** — Renamed "Bookmark" to "Pin/Unpin" with pin icon for clearer semantics
- **Shared MoreMenuLabel** — Extracted reusable ellipsis menu button with hover highlight effect, used across ServiceRowView and RunningServiceCard
- **Cursor Behavior Cleanup** — Removed redundant `NSCursor` push/pop calls from service rows and cards for smoother interaction
- **Settings Layout** — Added theme picker to Appearance section; updated version display to v1.2; increased Settings window height for new controls
- **App Launch** — Respects saved Dock icon preference and appearance mode on startup instead of forcing Dock visibility

---

## [v1.2.0] — 2026-02-27

### 🚀 Power User Experience

#### New Features
- **Bookmark / Pin System** — Pin frequently used services for quick access; pinned services appear first in each category
- **Background Mode** — Run as menu bar-only app; hide Dock icon to free up space
- **MCP Server Monitoring** — Track Model Context Protocol servers from Antigravity IDE; single pane of glass for all dev services
- **JSON Export** — Copy service data as JSON for AI agent consumption; per-service or bulk export
- **Service Restart** — Restart non-Docker services directly from DockStation via Terminal.app with environment preservation
- **Service Icons** — 22 bundled SVG icons (Docker, Next.js, Vite, Redis, PostgreSQL, etc.) + automatic favicon fetching from localhost

#### Improvements
- **@Observable Migration** — Upgraded to SwiftUI `@Observable` macro for per-property view tracking and better performance
- **Favicon Priority** — Icon resolution: bundled SVG → localhost favicon → category SF Symbol fallback
- **Brand Colors** — Service icons use brand-accurate colors

---

## [v1.1.0] — 2026-02-26

### 🧠 Smart Service Management

#### New Features
- **Dashboard Rebuild** — 2-tab layout (Running / Stopped) with category grouping (Dev Servers, Docker, Tools)
- **Service Intelligence** — Auto-categorize services; filter system processes; Docker container name detection
- **Inline Rename** — Click service name → edit → Enter to save to registry
- **Docker Start** — Start stopped Docker containers directly from the Stopped tab
- **Service Registry** — Persistent service metadata at `~/.dockstation/registry.json`

#### Bug Fixes
- Docker stop no longer kills the daemon — uses `docker stop <container>` instead of `kill(pid)`
- Fixed card layout, cursor styles, and tab click areas
- Fixed WCAG contrast ratios for text readability
- Fixed empty states and header button interactions

---

## [v1.0.0] — 2026-02-26

### 🎉 Initial Release

#### Features
- **Auto-detection** — Scans TCP ports via `lsof` to find all running services
- **Menu Bar App** — Compact popover for quick glance at running services
- **Dashboard Window** — Full detail view with service monitoring
- **Process Control** — Kill processes, open in browser
- **CPU & Memory Monitoring** — Real-time resource usage via native `proc_pidinfo` API
- **macOS Notifications** — Alerts for new ports, crashes, and conflicts
- **Settings** — Configurable port range filter, scan interval, notification preferences
- **Docker Safety** — Individual container stop (preserves Docker daemon)
- **Distribution** — Custom app icon, `.dmg` packaging script

#### Tech Stack
- Swift + SwiftUI (macOS 14+)
- Zero external dependencies
- MVVM architecture
- No App Sandbox (distributed via `.dmg`)
