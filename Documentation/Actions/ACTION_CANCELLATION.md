# Action cancellation

Emergency Stop disables admission, removes waiting entries, and cancels active cooperative work. The menu bar and Applications panel expose the stop. Lifecycle stop, restart and quit also close admission. The default execution deadline is ten seconds, clamped to thirty seconds. AppKit and Core Audio calls already submitted to the OS can complete with an unknown final effect after timeout or cancellation.
