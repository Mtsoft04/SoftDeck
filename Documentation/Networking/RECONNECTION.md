# Reconnection

Reconnection is opt-in, scoped to the selected trusted Agent, and uses exponential backoff with bounded jitter. Delays start at approximately one second and cap at 30 seconds. An attempt sequence is limited to 10 retries. Each retry rediscovers the endpoint, re-verifies TLS and peer trust, performs fresh proof, and requests a new full snapshot. Security failures terminate retries. Manual disconnect and background cancel pending delays.
