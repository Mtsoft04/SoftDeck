# Release testing

Run `Scripts/test-security.sh`, `Scripts/test-android.sh` and `Scripts/test-windows.sh`. Run the dispatch suites only against owned devices and isolated fixtures. Verify pairing codes, wrong certificate pins, wrong or replaced resources, revocation, and emergency stop. Test installation, restart and upgrade separately. Use harmless generated resources and avoid replacing existing macOS user data.

Use `Scripts/test-cloud-migration.sh` to apply the migration and run the fixture RLS tests in an isolated local PostgreSQL 18 container. It uses a locally available image and publishes no ports.

[Resource test cases](../Resources/RESOURCE_TESTING.md) · [Windows VM acceptance](../Windows/VM_TESTING.md) · [Actual results](TEST_REPORT.md).
