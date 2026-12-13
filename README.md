# Grinder

A lightweight, native macOS SwiftUI Pomodoro timer built for Mac App Store distribution (App Sandbox enabled).

## Docs
- [Project Vision & Specification](doc/PROJECT_VISION.md)
- [Architecture](doc/ARCHITECTURE.md)

## Requirements
- macOS 27.2+
- Xcode 27.2+ (Swift 6)

## Build & Test
Open `Grinder.xcodeproj` in Xcode, or run from the command line:

```bash
# Build
xcodebuild -project Grinder.xcodeproj -scheme Grinder -destination 'platform=macOS' build

# Run unit tests
xcodebuild -project Grinder.xcodeproj -scheme Grinder -destination 'platform=macOS' test
```
