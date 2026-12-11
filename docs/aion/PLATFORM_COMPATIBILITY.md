# Platform compatibility

| Surface | Android | Web and iPhone PWA |
| --- | --- | --- |
| Workout and preferences | SharedPreferences and existing state format | Browser SharedPreferences on the same origin, or existing self-hosted state API when available |
| User media | Application documents, native gallery and video export | Persistent custom media requires a compatible self-hosted server. Bundled exercise assets are shipped with the app. |
| Import and export | Native picker, share sheet and backup integration | Browser picker and downloads. Verify file types and limits in Safari. |
| Rest and workouts | Native alerts, live notifications and haptics | Foreground timing and browser audio are separate from background notification delivery. Test suspension and resume. |
| Native integrations | Health Connect, Wear OS, NFC, launcher widgets and tiles, and gallery bridges | Platform guards keep native entry points on supported hosts. |
| Browser shell | Android app entry point | Relative manifest scope and start URL, standalone display, maskable and Apple touch icons, viewport-fit and existing responsive layout |

The self-hosted Docker build disables the Flutter-generated PWA worker. Preserve that behavior for authenticated deployments because private HTML and state need their existing server cache policy. The Flutter 3.50.2 static release build emits a worker that unregisters itself. Static hosting needs a reviewed cache and update strategy before claiming offline relaunch. Serve over HTTPS and keep the Flutter base href aligned with the deployment path.

Verify install, standalone launch, tabs and back navigation, sync reconnect, CSV and ZIP handling, storage after reload, and layout around iPhone safe areas on an actual iPhone. Pick a supported browser matrix before release.
