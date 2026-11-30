# Dependencies

Dependencies use a plugin ID and minimum version. Installation validates existence, version, graph cycles and a maximum depth of eight. Activation and dispatch require active, trusted dependency installations. Dependency traversal memoizes depths and stops when a branch exceeds the limit. Uninstall rejects removal of an installed dependency. There is no automatic discovery or download of dependency packages.
