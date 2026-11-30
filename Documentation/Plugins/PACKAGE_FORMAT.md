# Package format

A .softdeckplugin file is a canonical UTF-8 JSON envelope, schema 1. It contains one Base64 manifest and an optional signature object. The manifest is canonical JSON with sorted keys and unescaped slash characters. The SDK writes the exact accepted representation. The package ceiling is 64 KiB and the decoded manifest ceiling is 40 KiB.

The envelope has no filesystem entry model, compression, link metadata or resource payloads. ZIP, executable formats, extra members and multi-file archives are rejected. The importer reads a bounded file from the system picker and does not extract paths.
