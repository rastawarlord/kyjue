# Build and project layout

## Requirements

- macOS with Xcode
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) to generate the Xcode project

## Build the macOS app

```
xcodegen generate
xcodebuild -project Kyjue.xcodeproj -scheme kyjue-Mac -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

`Kyjue.xcodeproj` is generated from `project.yml` and is not stored in the repository. Run `xcodegen generate` after you add or remove files.

To package a numbered build for review, run `./scripts/package-mac.sh`.

## Platforms

Only the macOS app is being built now. The iPhone, iPad, and Apple Watch targets exist in `project.yml` but are not built or tested yet, so their builds may fail.

## Project layout

| Folder | Contents |
|---|---|
| `Shared/` | Models, services, views, and support code shared by the apps |
| `Apps/Mac/` | The macOS app |
| `Apps/iPhone/`, `Apps/iPad/`, `Apps/Watch/` | Deferred platform apps |
| `Tests/` | Unit and UI tests (testing is deferred for now) |
| `docs/` | Ticket rules, field specifications, agent guides, and this page |
| `scripts/` | Packaging, checks, and the ticket checker |
| `.gitlab/` | Code owners for review |
