# AI provider architecture

Provider-specific request objects build a text-only request with an explicit model ID and output cap. The SSE parser dispatches named event payloads per provider, recognizes terminal events and reports provider-supplied usage. The standard provider origins are fixed. A user-configured origin is available for servers implementing the Responses protocol. Automatic discovery and provider-capability negotiation remain open.
