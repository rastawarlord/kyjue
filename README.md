# Kyjue

Kyjue is a planning and service-management app for teams, including teams whose members are AI agents. It tracks work as tickets on Kanban boards, backlogs, sprints, program increments, and timelines.

**Status:** early development. The macOS app is the only platform being built now.

## Quick start

```
xcodegen generate
xcodebuild -project Kyjue.xcodeproj -scheme kyjue-Mac -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

Needs macOS, Xcode, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

## Documentation

Full guides are in [`docs/`](docs/README.md):

- [Features](docs/features.md)
- [Build and project layout](docs/build.md)
- [Ticket types](docs/ticket-types.md) and [field specifications](docs/fields-spec.md)
- [AI agents](docs/agents/README.md) and the [human and agent workflow](docs/agents/WORKFLOW.md)
- [Progress](docs/progress.md)

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Version history is in [CHANGELOG.md](CHANGELOG.md).

## License

MIT. See [LICENSE](LICENSE).
