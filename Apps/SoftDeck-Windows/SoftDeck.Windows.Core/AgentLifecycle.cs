namespace SoftDeck.Windows.Core;

public enum AgentStatus { Stopped, Running, EmergencyStopped }
public enum LocalAudioAction { VolumeUp, VolumeDown, Mute, Unmute }

/// The owner serializes commands on the Windows dispatcher.
public sealed class AgentLifecycle(Action<LocalAudioAction> execute)
{
    public AgentStatus Status { get; private set; }
    public bool Start()
    {
        if (Status != AgentStatus.Stopped) return false;
        Status = AgentStatus.Running;
        return true;
    }

    public void Stop() => Status = AgentStatus.Stopped;

    public bool EmergencyStop()
    {
        if (Status != AgentStatus.Running) return false;
        Status = AgentStatus.EmergencyStopped;
        return true;
    }

    public bool Resume()
    {
        if (Status != AgentStatus.EmergencyStopped) return false;
        Status = AgentStatus.Running;
        return true;
    }

    public bool TryExecute(LocalAudioAction action)
    {
        if (Status != AgentStatus.Running || !Enum.IsDefined(action)) return false;
        execute(action);
        return true;
    }
}
