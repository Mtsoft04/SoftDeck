# Plugin lifecycle

The picker validates and previews a candidate. Installation persists it disabled. Enabling and selecting grants are explicit operations. Each configurable change advances the revision. Updates begin disabled with empty grants and a new installation identity. Rollback also clears grants. Revoking a publisher disables its installed packages. Uninstall removes plugin-owned counter state and refuses removal if another installed package depends on it.
