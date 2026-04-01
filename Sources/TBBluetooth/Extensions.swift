//
//  Extensions.swift
//  TBBluetooth
//
//  Created by Todd Bowden on 4/1/26.
//

import Foundation
import CoreBluetooth

public extension CBPeripheral {
    var isConnecting: Bool { self.state == .connecting }
    var isConnected: Bool { self.state == .connected }
    var isDisconnecting: Bool { self.state == .disconnecting }
    var isDisconnected: Bool { self.state == .disconnected }
    
    @MainActor
    func waitForState(_ state: CBPeripheralState, timout: TimeInterval = 10) async throws {
        let start = Date()
        while self.state != state {
            try await Task.sleep(for: .milliseconds(10))
            if Date().timeIntervalSince(start) > timout {
                throw TBBluetoothError.peripheralTimeoutWaitingForState(self.identifier, state)
            }
        }
    }
    
    @MainActor
    func waitForConnectedStateIfConnecting(timout: TimeInterval = 10) async throws {
        if isConnecting {
            try await waitForState(.connected, timout: timout)
        }
    }
    
    /// Returns a list of the service ids that have not been discovered
    /// If all ids have already been discovered, returns an empty array
    func undiscoveredServiceIDs(ids: [CBUUID]?) -> [CBUUID]? {
        guard let ids else { return nil }
        guard ids.count > 0 else { return [] }
        guard let services else { return ids }
        let discoveredIDs = services.map { $0.uuid }
        return ids.filter { !discoveredIDs.contains($0) }
    }
    
    /// Returns a list of the discovered services for the ids
    func discoveredServices(ids: [CBUUID]) -> [CBService] {
        guard let services else { return [] }
        return services.filter { ids.contains($0.uuid) }
    }
    
    func discoveredService(id: CBUUID) throws -> CBService {
        guard let service = discoveredServices(ids: [id]).first else {
            throw TBBluetoothError.serviceWithUUIDNotFound(id.uuid)
        }
        return service
    }
    
}

extension CBMutableService {
    func add(characteristic: CBMutableCharacteristic) {
        if self.characteristics == nil {
            self.characteristics = [characteristic]
        } else {
            self.characteristics?.append(characteristic)
        }
    }
}

extension CBService {
    func mutableService() throws -> CBMutableService {
        if let mutableService = self as? CBMutableService {
            return mutableService
        } else {
            throw TBBluetoothError.cannotCastToMutableService(self.uuid.uuid)
        }
    }
    
    /// Returns a list of the discovered characteristicsfor the ids
    func discoveredCharacteristics(ids: [CBUUID]) -> [CBCharacteristic] {
        guard let characteristics else { return [] }
        return characteristics.filter { ids.contains($0.uuid) }
    }
    
    func discoveredCharacteristic(id: CBUUID) throws ->  CBCharacteristic {
        guard let characteristic = discoveredCharacteristics(ids: [id]).first else {
            throw TBBluetoothError.characteristicWithUUIDNotFound(id.uuid)
        }
        return characteristic
    }
    
    /// Returns a list of the characteristic ids that have not been discovered
    /// If all ids have already been discovered, returns an empty array
    func undiscoveredCharacteristicIDs(ids: [CBUUID]?) -> [CBUUID]? {
        guard let ids else { return nil }
        guard ids.count > 0 else { return [] }
        guard let characteristics else { return ids }
        let discoveredIDs = characteristics.map { $0.uuid }
        return ids.filter { !discoveredIDs.contains($0) }
    }
    
    /// Returns true if the two services are equivalent
    func isEquivalentTo(_ service: CBService) -> Bool {
        guard self.uuid == service.uuid else { return false }
        guard self.peripheral == service.peripheral else { return false }
        guard self.isPrimary == service.isPrimary else { return false }
        guard self.includedServices?.uuidsSet == service.includedServices?.uuidsSet else { return false }
        if self.characteristics == nil && service.characteristics == nil { return true }
        guard self.characteristics?.count == service.characteristics?.count else { return false }
        guard let serviceCharacteristics = service.characteristics?.dictionary else { return false }
        guard let selfCharacteristics = self.characteristics?.dictionary else { return false }
        guard Set(selfCharacteristics.keys) == Set(serviceCharacteristics.keys) else { return false }
        for id in Array(selfCharacteristics.keys) {
            guard let selfCharacteristic = selfCharacteristics[id] else { return false }
            guard let serviceCharacteristic = serviceCharacteristics[id] else { return false }
            guard selfCharacteristic.isEquivalentTo(serviceCharacteristic) else { return false }
        }
        return true
    }
}

extension CBCharacteristic {
    /// Returns true if the two characteristics are equivalent
    func isEquivalentTo(_ characteristic: CBCharacteristic) -> Bool {
        guard self.uuid == characteristic.uuid else { return false }
        guard self.service?.uuid == characteristic.service?.uuid else { return false }
        guard self.value == characteristic.value else { return false }
        guard self.properties == characteristic.properties else { return false }
        guard self.isNotifying == characteristic.isNotifying else { return false }
        return true
    }
}

extension CBMutableCharacteristic {
    static func readableCharacteristic(uuid: CBUUID, value: Data) -> CBMutableCharacteristic {
        CBMutableCharacteristic(type: uuid, properties: [.read, .broadcast], value: value, permissions: [.readable])
    }
    
    var isReadable: Bool {
        properties.contains(.read) && permissions.contains(.readable)
    }
    var isNotReadable: Bool {
        !isReadable
    }
}

extension CBUUID {
    var uuid: UUID {
        guard let uuid = UUID(uuidString: self.uuidString) else { return UUID() }
        return uuid
    }
}


extension Array where Element == CBService {
    var uuids: [CBUUID] {
        self.map { $0.uuid }
    }
    var uuidsSet: Set<CBUUID>? {
        Set(uuids)
    }
}

extension Array where Element == CBCharacteristic {
    var dictionary: [CBUUID: CBCharacteristic] {
        var dictionary: [CBUUID: CBCharacteristic] = [:]
        for characteristic in self {
            dictionary[characteristic.uuid] = characteristic
        }
        return dictionary
    }
}

extension Array where Element == CBMutableService {
    var dictionary: [CBUUID: CBMutableService] {
        var dictionary: [CBUUID: CBMutableService] = [:]
        for service in self {
            dictionary[service.uuid] = service
        }
        return dictionary
    }
}



