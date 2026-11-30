# Third-party dependency inventory

The candidate contains the source-level CycloneDX inventory `softdeck-source-sbom.cdx.json`. Android entries come from the resolved Release runtime Maven graph. Windows entries come from restored NuGet packages. Swift entries identify the repository packages, which use Apple platform frameworks. The inventory has limited coverage of individual native files and OS components.

The Windows portable packages include the upstream license files for Bouncy Castle and QRCoder, plus the Microsoft .NET and Windows Desktop runtime notices under `ThirdPartyNotices/`. The Setup definition copies the full directory into the install location. The NuGet metadata identifies both Bouncy Castle and QRCoder as MIT licensed. Review the Android dependency license and attribution inventory, including the ML Kit runtime, before external distribution. The repository does not declare a top-level distribution license in this checkout.

[QRCoder metadata](https://www.nuget.org/packages/QRCoder/1.8.0) · [Bouncy Castle metadata](https://www.nuget.org/packages/BouncyCastle.Cryptography/2.7.0).
