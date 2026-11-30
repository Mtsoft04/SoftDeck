# Updates and rollback

Import a newer signed package to preview and replace the same identity. Replacement is transactional and starts disabled. The previous signed release is available for a single explicit rollback when signature, publisher, platform, dependencies and no-expanded-permissions checks pass. Rollback does not reapply grants, prior integration scope or the previous version floor. A revoked key cannot be restored through rollback. Package auto-update URLs are unsupported.
