# Application lifecycle

SwiftUI starts bootstrap in a view task. The root shows loading, ready, or a recoverable error. Retry opens the original store. The app writes edits, selection, settings and onboarding completion as the corresponding changes happen. A failed save keeps the previous persisted state and exposes a local error.

The shell updates the observable lifecycle for active, inactive and background scene phases. Device reads and connection subscriptions use SwiftUI task cancellation and ignore cancelled results. Scene storage restores the selected tab when iOS restores the scene. SwiftData restores profile and deck across process launches.

Full-screen wake behavior acquires an idle-timer lease only for an active scene with the preference enabled. Dismissal, inactivity and background release the lease. The last release restores the previous system setting. Each full-screen presentation has a distinct lease so two scenes can release independently. The app uses foreground lifecycle APIs for these operations.
