# macOS action permissions

Current local AppKit and Core Audio actions use public APIs and introduce no new permission prompts or entitlements. AppKit or the target application may deny requests. Audio writes require a writable hardware property. Accessibility, Automation and Screen Recording status are still presented in the Agent's Permissions screen. Those OS settings do not enable the unavailable clipboard, pointer, keyboard or screenshot actions.
