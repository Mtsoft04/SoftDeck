# Authorization matrix

| Operation | Boundary |
| --- | --- |
| Mac audio | Valid WSS session, current audio grant, local dispatcher state, supported command |
| Active app on iOS | Valid WSS session and separate active-app grant |
| Studio Deck read | Current WSS session and grant tied to the published Deck |
| Local plugin effect | Valid installed package, enabled Action and exact granted capability |
| Cloud workspace read/write | Supabase session, row ownership and RPC authorization |
| Windows audio | Local UI and Running state |
