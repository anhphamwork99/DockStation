# Dock Station

> 🚀 macOS menu bar app to monitor and manage local dev services

![macOS](https://img.shields.io/badge/macOS-14+-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5.9+-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-5-0071E3?logo=swift&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-green)

Dock Station automatically detects and monitors all local development services running on your machine — Docker containers, Node.js servers, Python apps, databases, and more.

## ✨ Features

- **Auto-detection** — Scans TCP ports to find running services
- **Service Intelligence** — Identifies Docker, Node, Python, Ruby, PHP, Go, Java, and more
- **Menu Bar + Dashboard** — Quick glance from menu bar, full details in dashboard
- **Docker Integration** — Container-aware stop/start (doesn't kill the daemon)
- **MCP Monitoring** — Tracks Model Context Protocol servers
- **Favicon Icons** — Fetches service favicons for visual identification
- **Bookmarking** — Pin frequently used services for quick access
- **macOS Notifications** — Alerts when services start or stop
- **CPU & Memory** — Real-time resource monitoring per service

## 📦 Install

### Download DMG

1. Download `DockStation.dmg` from [Releases](https://github.com/anhphamwork99/DockStation/releases)
2. Open the DMG → drag `DockStation.app` to **Applications**
3. Launch from Applications

### Build from Source

```bash
git clone https://github.com/anhphamwork99/DockStation.git
cd DockStation
```

**Option A — Xcode:**
1. Open `DockStation.xcodeproj`
2. ⌘R to build and run

**Option B — Command line:**
```bash
chmod +x scripts/build-dmg.sh
./scripts/build-dmg.sh
# Output: build/DockStation.dmg
```

## ⚙️ Setup Notes

- **Disable App Sandbox** — Required for `lsof` and process monitoring
- **macOS 14+** — Uses SwiftUI 5 features
- **No sudo needed** — Only monitors your user's processes

## 🏗️ Architecture

```
DockStation/
├── DockStationApp.swift           ← @main entry point
├── Design/
│   └── Theme.swift                ← Design tokens (colors, spacing, motion)
├── Models/
│   ├── ServiceInfo.swift          ← Data model
│   ├── ServiceCategory.swift      ← Service type detection
│   └── ServiceRegistry.swift      ← Persistence
├── Services/
│   ├── PortScanner.swift          ← lsof scanning engine
│   ├── ProcessController.swift    ← Kill/open process
│   ├── ProcessMonitor.swift       ← CPU/RAM monitoring
│   ├── MCPMonitor.swift           ← MCP server tracking
│   ├── FaviconFetcher.swift       ← Favicon resolution
│   ├── ServiceIconResolver.swift  ← Icon mapping
│   ├── ServiceIntelligence.swift  ← Smart service detection
│   └── NotificationService.swift  ← macOS notifications
├── ViewModels/
│   └── ServiceListViewModel.swift ← MVVM, drives all views
└── Views/
    ├── Components/
    │   └── StatusDot.swift
    ├── MenuBar/
    │   ├── MenuBarView.swift
    │   └── ServiceRowView.swift
    └── Dashboard/
        ├── DashboardView.swift
        ├── SettingsView.swift
        └── Components/
            ├── CategoryHeader.swift
            ├── InlineRenameField.swift
            ├── RunningServiceCard.swift
            ├── ServiceIconView.swift
            ├── StoppedServiceCard.swift
            └── TabBar.swift
```

## 📄 License

MIT License — see [LICENSE](LICENSE) for details.
