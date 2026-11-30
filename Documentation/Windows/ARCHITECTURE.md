# Windows Agent architecture

The repository audit found nine Swift packages, two Xcode targets and a Supabase backup implementation. Swift Control v1 requires pinned TLS, a TLS exporter, P-256 signatures and distinct signed transcripts for challenge, client and server roles. A Windows listener requires access to the actual exporter on the same authenticated connection. Portable JSON and transcript compatibility can be verified independently. Windows uses Bouncy Castle TLS 1.3 to derive the exporter and uses .NET WebSocket framing following an authenticated upgrade. The listeners bind a selected private IPv4 address after local enablement.

The portable .NET core contains protocol validation and local agent state. The WPF app owns the Windows tray, dispatcher, locally approved Shell resources, DPAPI trust store and Windows Core Audio adapter. Apple's projects have no Windows dependencies. Build and installation tooling run outside the runtime guest.

```mermaid
flowchart LR
    App["SoftDeck.Windows.App"] --> Core["SoftDeck.Windows.Core"]
    App --> Desktop["WPF, Windows Forms, and Core Audio"]
    Tests["SoftDeck.Windows.Tests"] --> Core
    Tests --> Fixtures["Shared Control v1 and encrypted backup fixtures"]
    Swift["Swift Networking and Cloud tests"] --> Fixtures
```

Only local WPF events can enter the audio execution path. The portable protocol reader and backup reader run independently of the UI and operating-system effects.
