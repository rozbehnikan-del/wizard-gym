# Design system

Use GymColors for branded and semantic roles, including the background hierarchy, text, borders and feedback. AppTheme builds the Flutter ThemeData and text styles for light, dark and AMOLED. The approved Figma palette defines the Dark navy, Light cool-gray, and AMOLED black surfaces. Dark and AMOLED use cyan actions. Light uses the darker teal action from the Figma theme QA. The app retains bundled Nunito and its established language fallbacks.

AppSpacing and AppRadius hold shared spacing and shape values used by About and the shared sheet and picker. AppMotion contains durations used by shared UI feedback and the shell. AppLayout owns the desktop breakpoint and content widths consumed by DesktopScope.

Extend the existing UI kit for primary actions, screen headers and sheets. Reuse chart, training, exercise and navigation widgets through their current entry points. Use the app’s calm-motion setting and platform reduced-motion preference. Review new layouts at phone and wide widths, with keyboard focus, large text, and RTL.

The Figma wordmark is bundled for the Web startup loader, onboarding and About. Today reuses the existing runner artwork because its bytes match the Figma export. The navigation dock uses the approved surface, selection and primary-action colors with the existing Flutter controls and gesture routes. Dedicated square launcher and maskable exports remain pending.

[AION GYM rebrand canvas](https://www.figma.com/design/momsw3c1NC5iB3VIQmChNg/AthleteOS-%E2%80%94-CrossFit-V1-Product-Design?node-id=135-2)
