# Dependency security

The nine shared Swift packages use local paths. Windows consumes official .NET runtime packs with no explicit third-party PackageReference. Run Scripts/audit-dependencies.sh --advisories with access to official NuGet advisory data. The source SBOM does not enumerate operating-system frameworks or bundled runtime DLLs.
