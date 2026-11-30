# Queue and scheduling

Each admitted run has a captured immutable plan and execution ID. At most 20 jobs wait in FIFO order behind one active run. Duplicate active or queued Macro requests are rejected. A queued run expires after 60 seconds and can be cancelled before starting. No timed or unattended trigger creates a job.
