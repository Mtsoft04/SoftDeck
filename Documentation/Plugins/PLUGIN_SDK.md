# Plugin SDK contracts

The SDK consists of public PluginManifest, PluginKey, PluginActionDefinition and related Codable types in SoftDeckModels, plus PluginPackageVerifier in SoftDeckSecurity. A separate package would duplicate established model and security modules. Schema version 1 fixes the wire representation. Host implementation callbacks are app code. A plugin package cannot construct an authorization context or call a host API.
