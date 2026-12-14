# Windows 10 compatibility test build

Target: Windows 10 21H2 LTSC (19044), 22H2 (19045), and Windows 11. x64 first.
This is a test archive, not an installer. No claim of complete compatibility until tested on those systems.

## Run on the target system

1. Extract the entire CI artifact into a new directory.
2. Run `powershell -NoProfile -File .\Test-WindowsImports.ps1` from native 64-bit Windows PowerShell. Send back `windows-import-report.json`.
   A missing required import may explain a loader error; delay imports and dynamically loaded APIs need separate review.
3. Run `powershell -NoProfile -File .\Start-CompatibilityTest.ps1 -Mode normal`.
   If the app fails, try `solid`, `gpu`, `cpu`, `no-dcomp` (solid without DirectComposition), and `glass` separately.
   Modes have separate settings/log directories in `compat-test-data`.
4. Record the exit code and attach `rustyfiles.log` and `crash.log` if present.
   Test file browsing, tabs, context menus, copy/move with throwaway files, and preview.
5. Test Dock and Explorer integration separately in a VM/snapshot or a test user profile. The launcher separates settings and skips
   normal automatic registration/update paths, but explicitly enabling integration can still alter Windows.

The Mica compatibility options are opaque accent-tinted approximations, not native DWM Mica or a sampled wallpaper.
HyperGlass remains available; its DXGI fallback can exclude its own windows from screen capture.
Native Mica is preserved on Windows 11 22H2 and later.

Full shell replacement is experimental: Windows 10 does not have ShellAppRuntime.exe, so Settings/UWP/native dialogs may depend
on Explorer. Use the existing WithDock mode (Explorer remains running) for a normal desktop replacement experiment; do not make
the test build the Winlogon shell on a production account. No replacement for ShellAppRuntime is implemented.
