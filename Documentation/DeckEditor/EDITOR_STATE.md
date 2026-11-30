# Editor state

The main-actor model holds the immutable saved snapshot, editable snapshot, selection, revision, history and editor-local clipboard. Opening preview clears the current selection and invalidates drag payloads. Editing in the inspector uses a temporary value. Apply creates one history entry. Cancel closes the inspector.

Compact width presents the inspector in a sheet. Regular width displays it beside the canvas, with the sheet used at accessibility text sizes. The editor uses a full-screen presentation independent of dashboard fullscreen control.
