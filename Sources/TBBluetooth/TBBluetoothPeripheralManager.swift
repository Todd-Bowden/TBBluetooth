//
//  TBBluetoothPManagedr.swift
//  TBBluetooth
//
//  Created by Todd Bowden on 4/1/26.
//

import Foundation
import CoreBluetooth

public protocol TBBluetoothPeripheralDelegate: AnyObject {
    func bluetoothPeripheralManagerDidUpdateState(state: CBManagerState)
}

@MainActor
public final class TBBluetoothPeripheralManager: NSObject, @MainActor CBPeripheralManagerDelegate {
    let peripheralManagerID = "PeripheralManager"
    private var peripheralManager: CBPeripheralManager!

    /// Results Managers
    private let startAdvertisingResponseCoordinator = ResponseCoordinator<String,String>()
    private let addServiceResponseCoordinator = ResponseCoordinator<SendableCBUUID,SendableCBUUID>()
    
    /// Delegate
    public weak var delegate: TBBluetoothPeripheralDelegate?
    
    /// Services that have been added to the PeripheralManager
    private(set) var services: [CBUUID:CBService] = [:]
    var serviceUUIDs: [CBUUID] { Array(services.keys) }
    
    public override init() {
        super.init()
        peripheralManager = CBPeripheralManager(delegate: self, queue: .main, options: nil)
    }
    
    public init(backgroundMode: Bool) {
        super.init()
        if backgroundMode {
            let peripheralManagerOptions = [CBPeripheralManagerOptionRestoreIdentifierKey:peripheralManagerID]
            peripheralManager = CBPeripheralManager(delegate: self, queue: .main, options: peripheralManagerOptions)
        } else {
            peripheralManager = CBPeripheralManager(delegate: self, queue: .main, options: nil)
        }
    }
    
    
    // MARK: Peripheral Manager
    
    /// Get service and cast as CBMutableService
    func mutableService(id: CBUUID) -> CBMutableService? {
        services[id] as? CBMutableService
    }
    
    /// Publishes a service and any of its associated characteristics and characteristic descriptors to the local GATT database.
    @discardableResult
    public func add(service: CBMutableService, timeout: TimeInterval = 10) async throws -> CBService {
        /// if an equivalent service already exists, no need to add, just return the existing service
        if let existingService = services[service.uuid], existingService.isEquivalentTo(service) {
            print("equivalent service already exists")
            return existingService
        }
        /// if a service esists with the same id, but is not equivalent, remove the existing service before adding the new one
        if let existingService = services[service.uuid] {
            try remove(service: existingService.mutableService())
        }
        let timoutError = TBBluetoothError.timeoutAddingService(service.uuid.uuid)
        peripheralManager.add(service)
        try await addServiceResponseCoordinator.waitForResponse(id: service.uuid.sendable, timeout: timeout, timeoutError: timoutError)
        guard let service = services[service.uuid] else {
            throw TBBluetoothError.errorAddingService(service.uuid.uuid)
        }
        return service
    }
    
    /// Removes a specified published service from the local GATT database.
    public func remove(service: CBMutableService) {
        peripheralManager.remove(service)
        services[service.uuid] = nil
    }
    
    /// Remove service with the specified UUID
    public func remove(serviceID: CBUUID) {
        guard let service = mutableService(id: serviceID) else { return }
        remove(service: service)
    }
    
    /// Removes all published services from the local GATT database.
    public func removeAllServices() {
        peripheralManager.removeAllServices()
        services.removeAll()
    }
    
    /// Start advertising service ids.
    public func startAdvertising(serviceIDs: [CBUUID]) async throws {
        let advertisementData = [CBAdvertisementDataServiceUUIDsKey: serviceIDs]
        try await startAdvertising(advertisementData)
    }
    
    /// Advertises peripheral manager data.
    public func startAdvertising(_ advertisementData: [String : Any]? = nil, timeout: TimeInterval = 10) async throws {
        let advertisementData = advertisementData ?? [CBAdvertisementDataServiceUUIDsKey: serviceUUIDs]
        let timeoutError = TBBluetoothError.peripheralManagerStartAdvertisingTimeout
        peripheralManager.startAdvertising(advertisementData)
        try await startAdvertisingResponseCoordinator.waitForResponse(id: peripheralManagerID, timeout: timeout, timeoutError: timeoutError)
    }
    
    /// Stops advertising peripheral manager data.
    public func stopAdvertising() {
        peripheralManager.stopAdvertising()
    }
    
    ///  A Boolean value that indicates whether the peripheral is advertising data.
    public var isAdvertising: Bool {
        peripheralManager.isAdvertising
    }
    
    /// Sets the desired connection latency for an existing connection to a central device.
    public func setDesiredConnectionLatency(_ latency: CBPeripheralManagerConnectionLatency, for central: CBCentral) {
        peripheralManager.setDesiredConnectionLatency(latency, for: central)
    }
    
    // MARK: Peripheral Manager Proxy Delegate Callbacks
    
    public func peripheralManager(_ peripheral: CBPeripheralManager, willRestoreState dict: [String : Any]) {
        if let services = dict[CBPeripheralManagerRestoredStateServicesKey] as? [CBMutableService] {
            self.services = services.dictionary
        }
    }
    
    public func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        delegate?.bluetoothPeripheralManagerDidUpdateState(state: peripheralManager.state)
    }
    
    public func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: (any Error)?) {
        let id = service.uuid
        if error == nil {
            services[id] = service
        }
        Task { @MainActor [id, error] in
            if let error {
                await addServiceResponseCoordinator.fail(id: id.sendable, error: error)
            } else {
                await addServiceResponseCoordinator.resolve(id: id.sendable, value: id.sendable)
            }
        }
    }
    
    public func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: (any Error)?) {
        Task { @MainActor [error] in
            if let error {
                await startAdvertisingResponseCoordinator.fail(id: peripheralManagerID, error: error)
            } else {
                await startAdvertisingResponseCoordinator.resolve(id: peripheralManagerID, value: peripheralManagerID)
            }
        }
    }
    
    public func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        
    }
    
    public func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        
    }
    

}
