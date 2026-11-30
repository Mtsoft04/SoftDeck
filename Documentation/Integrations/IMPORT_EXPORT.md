# Import and export

The template format is JSON schema 1 and carries just an integration kind. Import reads at most 4 KiB, rejects unknown versions and opens a disabled draft for editing. Exports omit endpoints, headers, bodies, prompts, models, credential IDs, secrets and history. This deliberately minimal format avoids transferring hidden destination or credential data. Importing a cURL command and portable full request customization remain open.
