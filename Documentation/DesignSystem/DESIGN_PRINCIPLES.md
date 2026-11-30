# Design principles

Use native controls for keyboard handling, accessibility semantics and platform conventions. SoftDeck adds semantic color and spacing, a shared visual rhythm and a reusable deck tile with explicit state. Layouts use available width and let text expand at accessibility sizes. Feedback combines readable text with symbols or shape changes.

The package depends on Models for typed identity, grid positions, device state and action categories. Domain state stays in the app and application layers. Components take bindings, presentation values and callbacks. A tile in edit mode emits an edit intent. Theme is injected by the composition root. No component executes an action or chooses an authorization policy.
