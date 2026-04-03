//
//  ResponseCoordinator.swift
//  TBBluetooth
//
//  Created by Todd Bowden on 4/1/26.
//

import Foundation

enum ResponseCoordinatorError: Error {
    case alreadyWaitingForID
}

actor ResponseCoordinator<ID: Hashable, Value: Sendable>: Sendable {
    private var continuations: [ID: CheckedContinuation<Value, Error>] = [:]
    private var readyResults: [ID: Result<Value,Error>] = [:]
    private var timeoutTasks: [ID: Task<Void, Never>] = [:]

    @discardableResult
    func waitForResponse(id: ID, timeout: TimeInterval? = nil, timeoutError: (any Error & Sendable)? = nil) async throws -> Value {
        guard continuations[id] == nil else {
            throw ResponseCoordinatorError.alreadyWaitingForID
        }

        if let result = readyResults.removeValue(forKey: id) {
            switch result {
            case .success(let value):
                return value
            case .failure(let error):
                throw error
            }
        }

        return try await withCheckedThrowingContinuation { continuation in
            continuations[id] = continuation

            if let timeout, let timeoutError {
                let task = Task {
                    try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                    self.resumeWithTimeoutIfNeeded(id: id, error: timeoutError)
                }
                timeoutTasks[id] = task
            }
        }
    }

    func resolve(id: ID, value: Value) {
        cancelTimeoutTask(id: id)
        if let continuation = continuations.removeValue(forKey: id) {
            continuation.resume(returning: value)
        } else {
            readyResults[id] = .success(value)
        }
    }

    func fail(id: ID, error: Error) {
        cancelTimeoutTask(id: id)
        if let continuation = continuations.removeValue(forKey: id) {
            continuation.resume(throwing: error)
        } else {
            readyResults[id] = .failure(error)
        }
    }

    private func resumeWithTimeoutIfNeeded(id: ID, error: Error) {
        cancelTimeoutTask(id: id)
        if let continuation = continuations.removeValue(forKey: id) {
            continuation.resume(throwing: error)
        }
    }
    
    private func cancelTimeoutTask(id: ID) {
        timeoutTasks.removeValue(forKey: id)?.cancel()
    }
    
}
