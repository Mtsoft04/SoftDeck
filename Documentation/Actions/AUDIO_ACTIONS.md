# Audio actions

The adapter resolves the system default output per operation. It uses its main output scalar volume and mute property. A missing or read-only property is reported as unavailable, including devices that only offer per-channel settings. Read-back represents the value observed immediately after an accepted request. The HAL may update asynchronously, and the sampled value can lag or reflect device rounding.

[Apple Core Audio volume reference](https://developer.apple.com/library/archive/qa/qa1016/_index.html)
