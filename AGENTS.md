# Glide
- Search is the pure Swift layer for ordering, typed activity signals and unsigned model requests. Glide owns macOS integration and presentation. Only Glide may depend on Search.
- Keep navigation behind explicit actions. Route by stable identity, invalidate delayed results on interruption, and keep state owned by the model or a scoped actor.
- Do not read credentials, send model traffic or export personal records during development. Use synthetic fixtures. Keep the model preview offline until the user approves a change.
- Format with `xcrun swift-format format -i -r Sources Tests/SearchTests Package.swift`. Check with `swift test --disable-sandbox`, `node Tests/tabs.cjs`, `./dev --build`, and `codesign --verify --strict Glide.app`.
- Test the actual rendered UI after changing selection or shortcuts. Try Arc → Down → Finder → Codex and verify the row, ⌘L editor and Return target agree.
