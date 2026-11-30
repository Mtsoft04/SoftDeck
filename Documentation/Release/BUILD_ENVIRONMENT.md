# Build environment

Run `SOFTDECK_DOTNET=/path/to/dotnet Scripts/validate-environment.sh`. Requirements include macOS, Xcode with iPhoneOS, simulator and macOS SDKs, Python 3.9+, Java, the Android wrapper and API 36 Build Tools, platform-tools and .NET 10. Check free disk before starting parallel builds. The verified host uses Apple silicon and the exact versions in the build report.

The optional `SOFTDECK_BUNDLETOOL_JAR` points to a verified upstream bundletool. Inno Setup runs on the Windows CI runner. GitHub CLI is needed only to retrieve a particular run. [Build report](BUILD_REPORT.md).
