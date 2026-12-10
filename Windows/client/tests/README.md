# Windows host setup UI regression

From the repository root in PowerShell, with the same Qt 6 installation used for the Windows client build:

```powershell
& "$QtRoot\bin\qmltestrunner.exe" -platform offscreen -style Material `
  -import Windows/client/tests/imports -input Windows/client/tests/tst_LocalHost.qml `
  -o windows-host-ui-test.txt,txt
```

This test loads the production host setup page with a fake service-status provider and records browser handoffs instead of launching a browser. It checks the explicit approval/cancellation buttons, repeated approval prompts, local-only setup and application routes, invalid ports, and refresh/browser-error handling.

It does not test Sunshine itself, PIN acceptance, service installation or remote connectivity. Do those checks only with a disposable Sunshine configuration and dedicated test clients.
