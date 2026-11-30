# Action lifecycle

A local request enters the bounded serial dispatcher, waits for its turn, runs until completion or cooperative cancellation, and records a terminal outcome. The Applications panel presents running, stopped, and recent completed actions. Stop, restart and quit close local admission. Resume requires an explicit operator action. `ActionRegistry` publishes the existing in-process requested/completed domain events. Local native records stay on the Mac.
