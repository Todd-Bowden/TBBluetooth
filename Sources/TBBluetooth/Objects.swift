//
//  Objects.swift
//  TBBluetooth
//
//  Created by Todd Bowden on 4/1/26.
//

import Foundation
import CoreBluetooth

public struct TBPeripheralInfo  {
    let lastEncountered: Date
    let advertisementData: [String: Any]
    let rssi: NSNumber
}

struct SendableCBUUID: Hashable, Sendable {
    private let data: Data
    var cbuuid: CBUUID { CBUUID(data: data) }
    init(_ cbuuid: CBUUID) {
        data = cbuuid.data
    }
}

extension CBUUID {
    var sendable: SendableCBUUID { .init(self) }
}

struct UUID_CBUUID: Hashable, Sendable {
    let uuid: UUID
    private let cbuuidData: Data
    var cbuuid: CBUUID { CBUUID(data: cbuuidData) }
    
    init(uuid: UUID, cbuuid: CBUUID) {
        self.uuid = uuid
        self.cbuuidData = cbuuid.data
    }
}

struct UUID_CBUUIDx2: Hashable, Sendable {
    let uuid: UUID
    private let cbuuidData1: Data
    var cbuuid1: CBUUID { CBUUID(data: cbuuidData1) }
    private let cbuuidData2: Data
    var cbuuid2: CBUUID { CBUUID(data: cbuuidData2)  }
    
    init(uuid: UUID, cbuuid1: CBUUID, cbuuid2: CBUUID) {
        self.uuid = uuid
        self.cbuuidData1 = cbuuid1.data
        self.cbuuidData2 = cbuuid2.data
    }
}

