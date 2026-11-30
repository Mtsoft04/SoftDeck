# Heartbeat

The client and Agent send native WebSocket Ping control frames every 15 seconds and measure the corresponding Pong with a monotonic clock. A response is expected within 5 seconds. Three consecutive timeouts fail the session. Transport closure fails immediately. Before the first successful Pong, the UI displays a checking state. The correlated `system.ping` during startup checks application-level readiness.
