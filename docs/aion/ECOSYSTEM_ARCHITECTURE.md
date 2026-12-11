# Ecosystem architecture

AppBrand holds shared product identity and upstream attribution. FitState remains the source of training state and preferences. Store owns serialization and existing local persistence. ServerLink and the conditional browser transport own the optional self-hosted sync integration, person namespace, revision protocol and relative endpoints.

| Future integration | Integration point |
| --- | --- |
| Configuration and feature flags | Resolve deployment options at app startup. Keep AION endpoints and remote capabilities absent by default until a real service contract exists. |
| Identity and authentication | Introduce an identity provider through app startup when an approved authentication contract exists. Preserve the existing self-hosted sign-in and local-user behavior. |
| Preferences and synchronization | Retain Store serialization. Integrate an approved sync adapter at the storage boundary, with explicit account linking and conflict handling. |
| AI coaching, progression and discovery | Build an adapter that accepts only user-authorized workout context. Keep responses advisory until adopted through the existing training state and editing flows. |
| Analytics and consent | Gate events and cross-product context at their service boundaries. Keep consent versioned and revocable before collecting any remote data. |

Existing external-assistant flows export a prompt and import a user-pasted result. Remote AION identity, AI, analytics and consent are future integrations.
