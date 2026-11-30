# Profile switching

The dashboard Profile selector and searchable quick switcher provide manual activation. Selecting a different Profile can engage the persistent manual lock when automatic switching is enabled. The user can clear it in the Profile Switching sheet.

Automatic switching checks the connected Agent and current session, coalesces inputs for 500 ms and defers during Deck Editor work and protected fullscreen. Closing the editor or leaving protected fullscreen reevaluates the latest context. Context state is cleared when the session ends.
