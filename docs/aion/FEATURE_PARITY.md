# Feature parity inventory

| Area | Existing entry points and behaviors to exercise |
| --- | --- |
| Today and Train | Dashboard, date and activity controls, training picks, body-map selections, recommendations, readiness, quick start and resume |
| Routines and programs | Routine list and editor, archive, groups, weekly plan, rotation, calendar and days off, program templates, sharing, paste/file import, AI prompt export, progression and deload |
| Exercise library | Search and filters, custom exercises, aliases, notes, muscle and equipment data, detail, ladder and substitutions, exercise image/GIF/video |
| Live training | Session and set tracking, set kinds, RPE/RIR, timed and cardio sets, circuits, supersets, pause, timers, alarms, voice, finish and photos |
| History | Calendar, history filters, workout detail and editing, delete, notes and period exports |
| Progress | Trends, totals, personal records, compare, activity heatmap, muscle maps, recap, awards and share cards |
| Recovery and body | Readiness, recovery player, steps, sleep, heart rate, measures, photos, timeline, moments and journal |
| Nutrition | Food catalog and custom foods, dishes, plans, prep, water and protein, fasting, supplements and reminders, meal prompt import/export |
| Athlete tools | Calculators, activity routes and GPX, FIT export and Strava share, gym pass, NFC, saved places and equipment |
| Account and settings | Profile photo, onboarding, themes including AMOLED, units, text sizing, reduced motion, about/help, language, server settings, data erase and backup/import |
| Platform surfaces | Android launcher variants, widgets, tiles, notification actions, Wear OS pairing and logging, Health Connect, OS sharing, Web browser downloads and self-hosted sync |

The source inventory includes nested nutrition routes, secondary sheets and Wear OS. Existing compatibility suites include persistence, complete and ZIP backup round trips, plan sharing, real-file import, route stack, timers, onboarding and layout. Device-only surfaces require manual testing.

## Figma rollout map

The sequence follows the approved canvas. Keep routes, saved preferences and live-session actions wired to their existing implementations when applying layouts.

| Figma frames | Existing surfaces |
| --- | --- |
| 01–04 | Today, Progress and Train with muscle selection and workout review |
| 05–07 | Active workout, rest adjustment and workout completion |
| 08–12 | Exercise library and detail, History, Routines and Profile |
| 13–17 | Welcome and onboarding, start options, routine editing and history detail |
| 18–24 | Strength trends, body measurements, compare, muscle timeline, awards, recap and progress photos |
| 25–31 | Journal, note editing, places, gym passes, recovery, recovery timer and outdoor routes |
| 32–35 | Tools catalog, calculator details, external-assistant plan prompt and plan import |
| 36–41 | Nutrition overview, diary, food detail, meal plans and prep, supplements, and water |
| 42–50 | Settings, About, sharing, circuit, ladder, photos, sticker, Strava export, and backup |
| 51–52 | First workout empty state and appearance controls |
| 53–58 | Exercise filters, custom exercises, set and exercise options, area browsing, and training settings |
| 59–62 | Workout overview, workout imports, general settings, reminders and alarms |

The current layout pass covers the Today header and routine card, dock styling, and the wordmark slots on Welcome and About. Theme tokens flow through all existing surfaces. Use the table above to track the remaining layout and interaction work.
