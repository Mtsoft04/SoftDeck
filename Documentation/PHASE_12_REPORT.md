# SoftDeck Phase 12 · HTTP API and AI integrations

## Repository audit and baseline

The audit traced the existing workspace and eight Swift packages, Phase 01–11 reports, desktop Action Registry, authenticated control and device trust, Phase 11 Macro runtime, Deck editor, Profile tools, app settings, SwiftData archive and Keychain. The baseline built both Debug targets and passed all 108 shared-package tests. The repository has no committed baseline. Review used the working sources and the existing verification logs.

The earlier architecture had no HTTP runner, provider adapters or durable integration history. The authenticated Action Registry requires a Mac session. Phase 12 therefore places public API execution on iOS under explicit local review and leaves the Mac authorization path intact. There are no new package dependencies or deployment targets.

## Implemented workflows

| Area | Result |
| --- | --- |
| Integration Center | Create, edit, disable, duplicate as a disabled draft, delete, search, favorite, filter by collection and review run history. Status comes from saved configuration and actual outcomes. |
| HTTP and webhooks | Build requests with seven methods, query parameters, JSON, text or form content. Outbound Webhooks use POST. The client enforces request and resource timeouts, can be cancelled and limits response bytes. |
| Environments and templates | Save named HTTPS origins. Applying one copies the origin into a draft. n8n, GitHub, Home Assistant and CustomerHub drafts require real approved user configuration. |
| Authentication and storage | No auth, bearer, X-API-Key or Basic on REST and webhooks. Providers choose their respective header. A distinct Keychain namespace stores origin-bound secrets. The archive stores opaque references. |
| AI | OpenAI Responses, Gemini v1beta, Claude Messages and custom Responses-compatible endpoints. Save prompts, instructions and explicit model IDs. The Assistant can send ad hoc prompts and include the preceding exchange after user review. |
| Streaming and responses | Bounded SSE parsing publishes text as it arrives. Provider-specific final events determine completion and usage. Optional JSON path extraction provides a validated scalar for display or a Macro. |
| Deck and Macro | Deck buttons reference saved integrations by ID and open review. Macro review includes every external request reachable in the compiled plan. One approval is scoped to that plan and the selected revisions. Optional typed results feed existing Macro variables. |
| Usage and budget | Metadata history includes statuses and validated provider token counts. Atomic admission applies request limits over rolling 24-hour and 30-day windows, a daily output-token reservation, and minimum request spacing. |
| Interchange | Schema-1 JSON exports integration kind only. Import loads a bounded disabled draft. Credentials and request bodies stay out of template files. |

## Source inventory

```text
Apps/SoftDeck-iOS/Features/Integrations/
  IntegrationController.swift
  IntegrationCenter.swift
  IntegrationEditor.swift
  IntegrationAssistant.swift
  IntegrationEnvironments.swift
Packages/SoftDeckModels/Sources/SoftDeckModels/Integrations.swift
Packages/SoftDeckNetworking/Sources/SoftDeckNetworking/Integration{Endpoint,HTTP,Body,Providers}.swift
Packages/SoftDeckSecurity/Sources/SoftDeckSecurity/IntegrationVault.swift
Packages/SoftDeckStorage/Sources/SoftDeckStorage/IntegrationRecords.swift
Packages/SoftDeckNetworking/Tests/SoftDeckNetworkingTests/IntegrationHTTPTests.swift
Packages/SoftDeckStorage/Tests/SoftDeckStorageTests/IntegrationStoreTests.swift
Apps/SoftDeck-iOS/Tests/UI/IntegrationUITests.swift
Documentation/{Integrations,AI}/
```

The iOS composition, Settings, Home, Deck editor, Macro builder, Macro manager, navigation, English and Vietnamese string catalog and Xcode project were updated in place. The reusable Macro plan and runtime recognize the typed integration binding. A test covers typed output and Dry Run isolation. The library adds optional Integration records to the existing V1 archive. Existing data loads with empty Integration defaults. No Mac target code or authenticated WebSocket contract changed.

## Security, privacy and platform limits

The URLSession transport uses system TLS trust, an ephemeral session, no cookie or credential storage and a reject-all redirect delegate. An address preflight checks all DNS results against public address rules. URLSession can resolve the name again or honor system proxy settings, so this preflight does not guarantee isolation against DNS rebinding. Private network and signed secret URLs are unsupported.

The app displays each effective method, destination, model and payload before sending. Credentials are loaded only after admission and only for an approved origin. Secrets are never included in the review, history or template file. HTTP and AI output is data and cannot select a destination or credential. A mixed Macro keeps the existing authenticated Mac session pin. Effects stay sequential, no external request retries automatically, and uncertain remote results stop Macro dispatch. Foreground loss cancels active requests. Reopening the app marks unfinished attempts without replaying them.

The English and Vietnamese string catalogs cover Phase 12 controls and errors. Native forms support Dynamic Type and expose names for the primary controls. Full VoiceOver and accessibility coverage remains open.

## Provider contracts

- OpenAI Responses uses bearer authentication and response text SSE events. [OpenAI request and response reference](https://developers.openai.com/api/reference/resources/responses/methods/create)
- Gemini uses the Generative Language v1beta streaming endpoint and Gemini content and usage payloads. [Gemini generate content reference](https://ai.google.dev/api/generate-content)
- Claude uses bearer authorization and the Messages endpoint with API version 2026-10-21. [Claude Messages reference](https://platform.claude.com/docs/en/api/messages/create), [Claude API versioning](https://platform.claude.com/docs/en/api/versioning?version=2026-10-21)

The adapter tests use injected fixture transport and never transmit a billable request. Live verification requires a user-provided key and model entitlement for each provider. Xcode showed the physical iPhone unavailable.

## Verification

Manifest dumping, dependency resolution, builds and tests passed for all eight packages. The suite passed 122 tests, including 40 networking and 30 storage tests. A local benchmark in that run measured 4.28 ms for 100 fixture round trips through request construction, injected transport, JSON mapping and typed output. It excludes DNS, TLS, provider processing and billing. The Xcode iOS simulator and macOS Agent Debug and Release builds succeeded. SwiftLint and SwiftFormat passed over 203 Swift files. Final build logs contained no strict concurrency diagnostics.

The full iPhone simulator suite passed 16 unit tests and 10 UI tests. The integration scenario created a saved REST request, inspected its rendered destination and cancelled before sending. It assigned the integration to a Deck button, tapped it and inspected the same destination again. This scenario also passed on the final Debug build. The Phase 11 Macro builder, dry run and Deck-trigger regression passed in the full suite.

The macOS Agent suite passed nine unit tests and three UI tests. The optional Calculator launch check was skipped.

- [Request review screenshot](Integrations/Screenshots/iphone-request-review.png)
- [Review opened from a Deck button](Integrations/Screenshots/iphone-deck-review.png)

## Acceptance and next phase

The core iOS workflow is implemented. Full Phase 12 acceptance remains open. OAuth and provider registration, dynamic model discovery, arbitrary headers, full collection and environment variable management, cURL import, richer credential management, request-time JSON Schema, conversation persistence, request pricing and monetary budgets, full portable configuration, private-network mode, and live provider or hardware verification remain open.

For manual use, open **Settings → Integrations & AI**. Add a public HTTPS URL or choose a provider and enter an available model ID and key. Review the request preview before sending. Existing Mac Agent setup still applies for desktop actions in mixed workflows. Keep origin-bound credentials, explicit review and unknown-outcome semantics when extending integration support.

- [Integration guide](Integrations/README.md)
- [AI guide and official provider references](AI/README.md)
