using System;
using System.Runtime.InteropServices;
using SoftDeck.Windows.Core;

namespace SoftDeck.Windows.App;

internal static class WindowsAudio
{
    private static readonly Guid EnumeratorClass = new("BCDE0395-E52F-467C-8E3D-C4579291692E");
    private const int Render = 0;
    private const int Multimedia = 1;
    private const int InProcessServer = 1;

    internal static void Execute(LocalAudioAction action)
    {
        var type = Type.GetTypeFromCLSID(EnumeratorClass, throwOnError: true)!;
        var enumerator = (IDeviceEnumerator)Activator.CreateInstance(type)!;
        try
        {
            Marshal.ThrowExceptionForHR(enumerator.GetDefaultAudioEndpoint(Render, Multimedia, out var device));
            try { Update(device, action); }
            finally { Marshal.ReleaseComObject(device); }
        }
        finally { Marshal.ReleaseComObject(enumerator); }
    }

    private static void Update(IDevice device, LocalAudioAction action)
    {
        var interfaceId = typeof(IEndpointVolume).GUID;
        Marshal.ThrowExceptionForHR(device.Activate(ref interfaceId, InProcessServer, IntPtr.Zero, out var endpointObject));
        try
        {
            var endpoint = (IEndpointVolume)endpointObject;
            var context = Guid.Empty;
            if (action is LocalAudioAction.Mute or LocalAudioAction.Unmute)
            {
                Marshal.ThrowExceptionForHR(endpoint.SetMute(action == LocalAudioAction.Mute, ref context));
                return;
            }
            Marshal.ThrowExceptionForHR(endpoint.GetMasterVolumeLevelScalar(out var current));
            var delta = action == LocalAudioAction.VolumeUp ? 0.05f : -0.05f;
            Marshal.ThrowExceptionForHR(endpoint.SetMasterVolumeLevelScalar(Math.Clamp(current + delta, 0, 1),
                ref context));
        }
        finally { Marshal.ReleaseComObject(endpointObject); }
    }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IDeviceEnumerator
    {
        [PreserveSig] int EnumAudioEndpoints(int flow, int mask, out IntPtr devices);
        [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IDevice endpoint);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IDevice
    {
        [PreserveSig]
        int Activate(ref Guid interfaceId, int context, IntPtr parameters, [MarshalAs(UnmanagedType.IUnknown)] out object endpoint);
    }

    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IEndpointVolume
    {
        [PreserveSig] int RegisterControlChangeNotify(IntPtr callback);
        [PreserveSig] int UnregisterControlChangeNotify(IntPtr callback);
        [PreserveSig] int GetChannelCount(out uint channels);
        [PreserveSig] int SetMasterVolumeLevel(float decibels, ref Guid context);
        [PreserveSig] int SetMasterVolumeLevelScalar(float scalar, ref Guid context);
        [PreserveSig] int GetMasterVolumeLevel(out float decibels);
        [PreserveSig] int GetMasterVolumeLevelScalar(out float scalar);
        [PreserveSig] int SetChannelVolumeLevel(uint channel, float decibels, ref Guid context);
        [PreserveSig] int SetChannelVolumeLevelScalar(uint channel, float scalar, ref Guid context);
        [PreserveSig] int GetChannelVolumeLevel(uint channel, out float decibels);
        [PreserveSig] int GetChannelVolumeLevelScalar(uint channel, out float scalar);
        [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, ref Guid context);
    }
}
