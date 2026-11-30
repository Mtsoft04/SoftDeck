# Permission management

`AgentPermissionChecking` uses platform-independent values. `MacPermissionService` calls `AXIsProcessTrusted` and `CGPreflightScreenCaptureAccess` for non-prompting checks. A true result maps to Granted. A false result maps to Unknown because these APIs provide a Boolean and cannot reliably distinguish an unanswered request, denial or system restriction.

```mermaid
flowchart LR
    Active["Agent becomes active or Refresh"] --> Check["Check without prompt"]
    Click["User chooses Request access"] --> API["Native consent API"]
    API --> Check
    Check --> Verified["Granted or Unknown"]
    Verified --> Mapping["Local capability presentation"]
```

Only the explicit Request access button calls the native consent API. Automation has target-specific metadata and reports Unavailable. The app sends no Apple Events. System Settings guidance is visible in the permissions list. Screen Recording changes can require quitting and reopening the Agent. Accessibility prompts and grant changes require manual testing with a stable signed application. [Accessibility trust API](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions), [screen capture preflight](https://developer.apple.com/documentation/coregraphics/cgpreflightscreencaptureaccess)
