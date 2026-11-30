# Build guide

Install .NET 10 SDK, Bash and Python 3.9 or newer on the build host. From the repository root run:

```bash
(cd Apps/SoftDeck-Windows && dotnet run --project SoftDeck.Windows.Tests -c Release)
Scripts/build-windows.sh arm64
Scripts/package-windows.sh arm64
Scripts/build-windows.sh x64
Scripts/package-windows.sh x64
```

Each build defaults to Release and checks the application PE header and bundled desktop runtime. The build host needs access to official NuGet runtime packs on a cold restore.
