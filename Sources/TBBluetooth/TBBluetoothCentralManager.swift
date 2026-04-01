//
//  TBBluetoothCentralManager.swift
//  TBBluetooth
//
//  Created by Todd Bowden on 3/31/26.
//

import Foundation
import CoreBluetooth

public protocol TBBluetoothCentralDelegate: AnyObject {
    func bluetoothCentralManagerDidUpdateState(state: CBManagerState)
    func bluetoothDidDiscoverPeripheral(_ peripheral: CBPeripheral, info: TBPeripheralInfo)
}

@MainActor
public final class TBBluetoothCentralManager: NSObject, @MainActor CBCentralManagerDelegate, @MainActor CBPeripheralDelegate {
    let centralManagerID = "CentralManager"
    private var centralManager: CBCentralManager!
    
    /// Response Coordinators
    private let peripheralConnectionResponseCoordinator = ResponseCoordinator<UUID,UUID>()
    private let discoverServicesResponseCoordinator = ResponseCoordinator<UUID,UUID>()
    private let discoverCharacteristicsResponseCoordinator = ResponseCoordinator<UUID_CBUUID,UUID_CBUUID>()
    private let discoverDescriptorsResponseCoordinator = ResponseCoordinator<UUID_CBUUIDx2,UUID_CBUUIDx2>()
    private let readCharacteristicResponseCoordinator = ResponseCoordinator<UUID_CBUUIDx2,UUID_CBUUIDx2>()
    
    /// Delegate
    public weak var delegate: TBBluetoothCentralDelegate?
    
    /// Peripherals
    private(set) var encounteredPeripherals: [UUID:CBPeripheral] = [:]
    private(set) var encounteredPeripheralsInfo: [UUID:TBPeripheralInfo] = [:]
    private(set) var connectedPeripherals: [UUID:CBPeripheral] = [:]
    
    
    public override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: .main, options: nil)
    }
    
    public init(backgroundMode: Bool) {
        super.init()
        if backgroundMode {
            let centralManagerOptions = [CBCentralManagerOptionRestoreIdentifierKey:centralManagerID]
            centralManager = CBCentralManager(delegate: self, queue: .main, options: centralManagerOptions)
        } else {
            centralManager = CBCentralManager(delegate: self, queue: .main, options: nil)
        }
    }
    
    func encounteredPeripheral(id: UUID) throws -> CBPeripheral {
        guard let peripheral = encounteredPeripherals[id] else {
            throw TBBluetoothError.peripheralWithUUIDNotFound(id)
        }
        return peripheral
    }
    
    
    // MARK: Central Manager

    public func scanForPeripherals(withServices serviceUUIDs: [CBUUID]?, allowDuplicates: Bool) {
        let options = [CBCentralManagerScanOptionAllowDuplicatesKey: allowDuplicates]
        centralManager.scanForPeripherals(withServices: serviceUUIDs, options: options)
    }
    
    public func scanForPeripherals(withServices serviceUUIDs: [CBUUID]?, options: [String : Any]? = nil) {
        centralManager.scanForPeripherals(withServices: serviceUUIDs, options: options)
    }
    
    @discardableResult
    public func connectToPeripheral(id: UUID, autoReconnect: Bool, timeout: TimeInterval = 10) async throws -> CBPeripheral {
        let peripheral = try encounteredPeripheral(id: id)
        return try await connectToPeripheral(peripheral, autoReconnect: autoReconnect, timeout: timeout)
    }
    
    @discardableResult
    public func connectToPeripheral(_ peripheral: CBPeripheral, autoReconnect: Bool, timeout: TimeInterval = 10) async throws -> CBPeripheral {
        let options = [CBConnectPeripheralOptionEnableAutoReconnect: autoReconnect]
        return try await connectToPeripheral(peripheral, options: options, timeout: timeout)
    }
    
    @discardableResult
    public func connectToPeripheral(_ peripheral: CBPeripheral, options: [String : Any]? = nil, timeout: TimeInterval = 10) async throws -> CBPeripheral {
        /// if peripheral is already connected, return
        if peripheral.isConnected { return peripheral }
        /// if the peripheral is connecting wait for connected state
        try await peripheral.waitForConnectedStateIfConnecting()
     
        let timeoutError = TBBluetoothError.peripheralConnectionTimeout(peripheral.identifier)
        centralManager.connect(peripheral, options: options)
        let id = try await peripheralConnectionResponseCoordinator.waitForResponse(id: peripheral.identifier, timeout: timeout, timeoutError: timeoutError)
        guard id == peripheral.identifier else { throw TBBluetoothError.peripheralConnectionFailed(id, nil) }
        return peripheral
    }
    
    
    // MARK: Central Manager Delegate Callbacks
    
    public func centralManager(_ central: CBCentralManager, willRestoreState dict: [String : Any]) {
        
    }
    
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        delegate?.bluetoothCentralManagerDidUpdateState(state: centralManager.state)
    }
    
    public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        peripheral.delegate = self
        encounteredPeripherals[peripheral.identifier] = peripheral
        let info = TBPeripheralInfo(lastEncountered: Date(), advertisementData: advertisementData, rssi: RSSI)
        encounteredPeripheralsInfo[peripheral.identifier] = info
        delegate?.bluetoothDidDiscoverPeripheral(peripheral, info: info)
    }
    
    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let id = peripheral.identifier
        Task { @MainActor [id] in
            await peripheralConnectionResponseCoordinator.resolve(id: id, value: id)
        }
    }
    
    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let id = peripheral.identifier
        let err = TBBluetoothError.peripheralConnectionFailed(id, error)
        Task { @MainActor [id, err] in
            await peripheralConnectionResponseCoordinator.fail(id: id, error: err)
        }
    }
    

    // MARK: Peripherals
    
    @discardableResult
    public func discoverServices(ids: [CBUUID], peripheral: CBPeripheral, timeout: TimeInterval = 10) async throws -> [CBService] {
        /// get a list of service uuids that have not already been discovered
        let undiscoveredServiceIDs = peripheral.undiscoveredServiceIDs(ids: ids)
        /// if the list of undiscovered service is empty, just return the already discovered services
        if let undiscoveredServiceIDs, undiscoveredServiceIDs.isEmpty {
            return peripheral.discoveredServices(ids: ids)
        }
        /// connect to the peripheral (will just return if already connected)
        try await connectToPeripheral(peripheral)
        peripheral.delegate = self
        let timeoutError = TBBluetoothError.peripheralDiscoverServicesTimeout(peripheral.identifier)
        peripheral.discoverServices(undiscoveredServiceIDs)
        try await discoverServicesResponseCoordinator.waitForResponse(id: peripheral.identifier, timeout: timeout, timeoutError: timeoutError)
        return peripheral.discoveredServices(ids: ids)
    }
    
    @discardableResult
    public func discoverCharacteristics(ids: [CBUUID], service: CBService, timeout: TimeInterval = 10) async throws -> [CBCharacteristic] {
        guard let peripheral = service.peripheral else {
            throw TBBluetoothError.servicePeripheralIsNil
        }
        /// get a list of characteristic uuids that have not already been discovered
        let undiscoveredCharacteristicIDs = service.undiscoveredCharacteristicIDs(ids: ids)
        /// if the list is empty, just return the already discovered characteristics
        if let undiscoveredCharacteristicIDs, undiscoveredCharacteristicIDs.isEmpty {
            return service.discoveredCharacteristics(ids: ids)
        }
        /// connect to peripheral (will just return if already connected)
        try await connectToPeripheral(peripheral)
        peripheral.delegate = self
        /// throw this error if a timeout occurs
        let timeoutError = TBBluetoothError.discoverCharacteristicsTimeout(peripheral.identifier, service.uuid.uuid)
        let id = UUID_CBUUID(uuid: peripheral.identifier, cbuuid: service.uuid)
        peripheral.discoverCharacteristics(undiscoveredCharacteristicIDs, for: service)
        try await discoverCharacteristicsResponseCoordinator.waitForResponse(id: id, timeout: timeout, timeoutError: timeoutError)
        return service.discoveredCharacteristics(ids: ids)
    }
    
    @discardableResult
    public func discoverDescriptors(characteristic: CBCharacteristic, timeout: TimeInterval = 10) async throws -> [CBDescriptor] {
        guard let service = characteristic.service else {
            throw TBBluetoothError.characteristicServiceIsNil
        }
        guard let peripheral = service.peripheral else {
            throw TBBluetoothError.servicePeripheralIsNil
        }
        /// connect to peripheral (will just return if already connected)
        try await connectToPeripheral(peripheral)
        peripheral.delegate = self
        let timeoutError = TBBluetoothError.discoverDescriptorsTimeout(peripheral.identifier, service.uuid.uuid, characteristic.uuid.uuid)
        let id = UUID_CBUUIDx2(uuid: peripheral.identifier, cbuuid1: service.uuid, cbuuid2: characteristic.uuid)
        peripheral.discoverDescriptors(for: characteristic)
        try await discoverDescriptorsResponseCoordinator.waitForResponse(id: id, timeout: timeout, timeoutError: timeoutError)
        return characteristic.descriptors ?? []
    }
    
    public func readValue(peripheralID: UUID, serviceID: CBUUID, characteristicID: CBUUID, timeout: TimeInterval = 10) async throws -> Data? {
        /// look for peripheral, throw error if unknown
        let peripheral = try encounteredPeripheral(id: peripheralID)
        /// connect to peripheral (will just return if already connected)
        try await connectToPeripheral(peripheral)
        /// discover service (will just return if already discovered)
        try await discoverServices(ids: [serviceID], peripheral: peripheral)
        let service = try peripheral.discoveredService(id: serviceID)
        /// discover characteristic(will just return if already discovered)
        try await discoverCharacteristics(ids: [characteristicID], service: service)
        let characteristic = try service.discoveredCharacteristic(id: characteristicID)
        return try await readValue(characteristic: characteristic, timeout: timeout)
    }
    
    public func readValue(characteristic: CBCharacteristic, timeout: TimeInterval = 10)  async throws -> Data? {
        guard characteristic.properties.contains(.read) else {
            throw TBBluetoothError.characteristicIsNotReadable(characteristic.uuid.uuid)
        }
        guard let service = characteristic.service else {
            throw TBBluetoothError.characteristicServiceIsNil
        }
        guard let peripheral = service.peripheral else {
            throw TBBluetoothError.servicePeripheralIsNil
        }
        /// connect to peripheral (will just return if already connected)
        try await connectToPeripheral(peripheral)
        peripheral.delegate = self
        let timeoutError = TBBluetoothError.readCharacteristicValueTimeout(peripheral.identifier, service.uuid.uuid, characteristic.uuid.uuid)
        let id = UUID_CBUUIDx2(uuid: peripheral.identifier, cbuuid1: service.uuid, cbuuid2: characteristic.uuid)
        peripheral.readValue(for: characteristic)
        try await readCharacteristicResponseCoordinator.waitForResponse(id: id, timeout: timeout, timeoutError: timeoutError)
        return characteristic.value
    }
    
    
    // MARK: Peripheral Delegate Callbacks
    
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let id = peripheral.identifier
        Task { @MainActor [id, error] in
            if let error {
                await discoverServicesResponseCoordinator.fail(id: id, error: error)
            } else {
                await discoverServicesResponseCoordinator.resolve(id: id, value: id)
            }
        }
    }
    
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let id = UUID_CBUUID(uuid: peripheral.identifier, cbuuid: service.uuid)
        Task { @MainActor [id, error] in
            if let error {
                await discoverCharacteristicsResponseCoordinator.fail(id: id, error: error)
            } else {
                await discoverCharacteristicsResponseCoordinator.resolve(id: id, value: id)
            }
        }
    }
    
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverDescriptorsFor characteristic: CBCharacteristic, error: (any Error)?) {
        guard let service = characteristic.service else { return }
        let id = UUID_CBUUIDx2(uuid: peripheral.identifier, cbuuid1: service.uuid, cbuuid2: characteristic.uuid)
        Task { @MainActor [id, error] in
            if let error {
                await discoverDescriptorsResponseCoordinator.fail(id: id, error: error)
            } else {
                await discoverDescriptorsResponseCoordinator.resolve(id: id, value: id)
            }
        }
    }
    
    public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?) {
        guard let service = characteristic.service else { return }
        let id = UUID_CBUUIDx2(uuid: peripheral.identifier, cbuuid1: service.uuid, cbuuid2: characteristic.uuid)
        Task { @MainActor [id, error] in
            if let error {
                await readCharacteristicResponseCoordinator.fail(id: id, error: error)
            } else {
                await readCharacteristicResponseCoordinator.resolve(id: id, value: id)
            }
        }
    }
    
}

