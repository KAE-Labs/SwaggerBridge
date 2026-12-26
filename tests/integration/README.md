# Integration tests

These run the built connector against a mock API (`tests/mock/server.mjs`), which the test runner starts and stops on port 8099.

```powershell
./tools/forge.ps1 build generic
./tools/forge.ps1 test integration
```

Header comments tell the runner what a test needs:

- `// credential: <Anonymous|Key|UsernamePassword> <url>` sets a credential for everything under that URL. It goes into a temporary file, not your own credential store.
- `// expect-error: <text>` marks a test that should fail with a message containing that text.

To cover a new API behavior, add an endpoint to the mock and a `Fact` here. `tests/live/` holds the few checks that call real public APIs.
