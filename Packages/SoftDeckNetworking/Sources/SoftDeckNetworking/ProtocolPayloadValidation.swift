import SoftDeckModels

extension ProtocolCodec {
    func validatePayload(_ payload: MessagePayload, version: ProtocolVersion) throws {
        switch payload {
        case let .handshake(message): try validateHandshake(message, version: version)
        case let .authentication(message): try validateAuthentication(message)
        case let .device(message): try validateDevice(message)
        case let .action(message): try validateAction(message)
        case let .failure(.unsupportedMessage(body)):
            let allowed = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"
            guard (1 ... 64).contains(body.rejectedType.utf8.count), body.rejectedType.allSatisfy(allowed.contains)
            else { throw ProtocolFailure.invalidPayload }
        case .heartbeat, .synchronization, .failure: break
        }
    }

    private func validateHandshake(_ message: HandshakeMessage, version: ProtocolVersion) throws {
        switch message {
        case let .hello(body):
            guard (1 ... 16).contains(body.versions.count), Set(body.versions).count == body.versions.count
            else { throw ProtocolFailure.invalidPayload }
        case let .welcome(body):
            guard supports(body.selectedVersion), body.selectedVersion == version
            else { throw ProtocolFailure.unsupportedVersion }
        case .disconnect: break
        }
    }

    private func validateAuthentication(_ message: AuthenticationMessage) throws {
        switch message {
        case let .challenge(body):
            guard (16 ... 128).contains(body.challenge.count) else { throw ProtocolFailure.invalidPayload }
        case let .response(body):
            guard (16 ... 4096).contains(body.proof.count) else { throw ProtocolFailure.invalidPayload }
        case let .result(body):
            guard (body.status == .accepted) == (body.sessionID != nil) else { throw ProtocolFailure.invalidPayload }
        }
    }

    private func validateDevice(_ message: DeviceMessage) throws {
        switch message {
        case let .information(body):
            guard (1 ... 120).contains(body.displayName.utf8.count),
                  body.displayName.contains(where: { !$0.isWhitespace }),
                  (try? SemanticVersion(body.operatingSystemVersion)) != nil,
                  (try? SemanticVersion(body.applicationVersion)) != nil
            else { throw ProtocolFailure.invalidPayload }
        case let .capabilities(body):
            guard Set(body.values).count == body.values.count else { throw ProtocolFailure.invalidPayload }
        case let .status(body):
            guard body.agentStatus == .running || body.connectedDeviceCount == 0
            else { throw ProtocolFailure.invalidPayload }
        }
    }

    private func validateAction(_ message: ActionMessage) throws {
        switch message {
        case let .executionRequest(body):
            guard (try? body.domainRequest()) != nil else { throw ProtocolFailure.invalidPayload }
        case let .executionResult(body):
            guard Self.validTimestamp(body.startedAt), body.finishedAt.map(Self.validTimestamp) ?? true,
                  (try? body.domainResult()) != nil
            else { throw ProtocolFailure.invalidPayload }
        case .cancellationRequest: break
        }
    }
}
