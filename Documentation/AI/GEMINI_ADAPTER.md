# Gemini adapter

Uses the Generative Language API v1beta streamGenerateContent endpoint with alt=sse. Authentication uses x-goog-api-key. The request uses contents, optional systemInstruction and generationConfig.maxOutputTokens. The parser reads candidate text and usageMetadata and rejects blocked responses. Enter the model ID without the models/ prefix.

[Generate content reference](https://ai.google.dev/api/generate-content) · [Model reference](https://ai.google.dev/api/models)
