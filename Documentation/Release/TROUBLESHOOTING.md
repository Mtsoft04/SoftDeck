# Troubleshooting

| Symptom | Check |
| --- | --- |
| Gradle or SDK fails | Verify JDK, wrapper, SDK 36 and Build Tools 36.0.0 using the environment script. Preserve the wrapper and dependency verification. |
| Apple build or signature fails | Run `xcode-select -p`, check SDKs and confirm signing entitlements match the authorized profile. |
| iPhone rejects IPA | Generate a development-signed application with its valid provisioning. The unsigned packaging output is for signing preparation. |
| macOS or Windows blocks launch | Review actual signing status and local system policy. Choose the correct architecture and trusted package. |
| Agent not found | Verify private network, OS permissions, guest address and firewall policy. Test direct IPv4 where supported. |
| Pairing or resource denied | Verify the code and local trust, selected Agent, approval and resource availability. Relink moved resources locally. |
