# Auto-save and recovery

Studio coalesces edits with a 550 ms delay. It writes the matching base and replacement to an atomic local recovery draft, then commits the replacement and revision in SwiftData. The matching draft is removed after a successful commit. A draft with the same base can be recovered. An incompatible base requires an explicit recovery decision. Unstaged edits made just before a crash may be lost.
