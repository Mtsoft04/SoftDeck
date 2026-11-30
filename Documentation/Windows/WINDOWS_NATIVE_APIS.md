# Windows native APIs

The adapter uses `IMMDeviceEnumerator`, `IMMDevice` and `IAudioEndpointVolume` for the default multimedia render endpoint. No shell or keyboard injection APIs are used. [Microsoft Core Audio documentation](https://learn.microsoft.com/en-us/windows/win32/api/endpointvolume/nn-endpointvolume-iaudioendpointvolume).
