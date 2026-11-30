# Resource coordination

The iOS coordinator runs one Macro at a time and queues explicit runs. Parallel branches can evaluate and wait concurrently. Actual effects remain sequential. Audio calls share the existing Agent permission checks, request rate limit and dispatcher. Sequential Macro audio is paced to stay within the existing Agent rate limit.
