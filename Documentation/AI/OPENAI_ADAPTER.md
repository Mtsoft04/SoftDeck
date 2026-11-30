# OpenAI adapter

Uses the Responses endpoint at POST /v1/responses with bearer authorization, stream enabled, store set to false and a user-provided model ID. Text arrives in response.output_text.delta and usage in response.completed. Error and incomplete terminal events do not count as success. A BYOK key and a model enabled for the account are required.

[Responses request reference](https://developers.openai.com/api/reference/resources/responses/methods/create) · [Responses streaming events](https://developers.openai.com/api/reference/resources/responses/streaming-events)
