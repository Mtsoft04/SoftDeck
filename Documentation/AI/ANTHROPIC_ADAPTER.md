# Anthropic Claude adapter

Uses POST /v1/messages with the documented 2026-10-21 API version, bearer authorization, a user-supplied model, max_tokens, optional system instructions and stream enabled. The parser reads text deltas, message-start and message-delta usage, and the message-stop completion marker.

[Messages request reference](https://platform.claude.com/docs/en/api/messages/create) · [Authentication](https://platform.claude.com/docs/en/manage-claude/authentication) · [Versioning](https://platform.claude.com/docs/en/api/versioning?version=2026-10-21) · [Streaming messages](https://platform.claude.com/docs/en/build-with-claude/streaming)
