# Does the shared core run without Apple?

A feasibility experiment for Windows and Android ([the plan](../../docs/windows-and-android.md)), not a product. `assemble.sh <folder>` copies `Shared/Sources/NexusCore` and its tests
into a separate package, exchanges Apple's frameworks for portable ones (`CryptoKit` → swift-crypto, `SQLite3` → the system's SQLite) and puts the files in `stand-ins/` where
nothing portable exists yet. `Shared/` itself is never changed. GitHub builds and tests it on Linux (`.github/workflows/portable-core.yml`) when this folder changes.
