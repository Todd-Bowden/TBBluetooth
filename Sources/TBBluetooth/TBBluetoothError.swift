//
//  TBBluetoothError.swift
//  TBBluetooth
//
//  Created by Todd Bowden on 4/1/26.
//

import Foundation
import CoreBluetooth

public enum TBBluetoothError: Error {
    case peripheralManagerStartAdvertisingTimeout
    case errorAddingService(UUID)
    case timeoutAddingService(UUID)
    case timeoutConnectingToPeripheral(UUID)
    case serviceWithUUIDNotFound(UUID)
    case serviceWithUUIDAlreadyExists(UUID)
    case characteristicWithUUIDNotFound(UUID)
    case mutableCharacteristicWithUUIDNotFound(UUID)
    case mutableCharacteristicWithUUIDNotReadable(UUID)
    case cannotCastToMutableService(UUID)
    case peripheralWithUUIDNotFound(UUID)
    case peripheralNotConnected(UUID)
    case peripheralConnectionTimeout(UUID)
    case peripheralConnectionFailed(UUID, Error?)
    case peripheralDiscoverServicesError(UUID)
    case peripheralDiscoverServicesTimeout(UUID)
    case peripheralTimeoutWaitingForState(UUID,CBPeripheralState)
    case peripheralServices(UUID)
    case servicePeripheralIsNil
    case discoverCharacteristicsTimeout(UUID,UUID)
    case characteristicServiceIsNil
    case discoverDescriptorsTimeout(UUID,UUID,UUID)
    case characteristicIsNotReadable(UUID)
    case readCharacteristicValueTimeout(UUID,UUID,UUID)
    case characteristicValueIsNil(UUID)
}
