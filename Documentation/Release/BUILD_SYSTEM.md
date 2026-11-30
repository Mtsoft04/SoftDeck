# Build system

Run `Scripts/build-all.sh --version 1.0.0`. The platform switches are `android`, `ios`, `macos` and `windows`. Specify `--mac-arch`, `--windows-arch` or `--skip-optional` to narrow the candidate. Choose `--output` for a new directory if the default already exists. The pipeline writes independent platform logs under .build-cache, stages verified assets, creates a manifest and then moves the candidate to the requested location. A failed platform or a missing Windows Setup compiler results in a nonzero exit even when other formats were produced.

Use `Scripts/build-all.sh --verify-only` after copying the candidate. Build Apple and Android locally on Mac and compile the Windows installer on a Windows runner. [Environment](BUILD_ENVIRONMENT.md) · [Windows CI](WINDOWS_CI_BUILD.md).
