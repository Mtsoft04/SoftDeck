# Macro data model

The existing Macro definition keeps its typed ID and adds revision metadata, scalar defaults and version-1 Codable steps. Identified nodes carry a stable Step ID and enabled flag. Legacy enum constructors retain their meaning. Definitions have a 100-node, 256-expanded-step, eight-structural-level and five-call-level budget. Storage caps the library at 200 definitions.
