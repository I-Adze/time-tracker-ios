//
//  UUID+RawRepresentable.swift
//  Focus
//
//  Lets UUID be used directly with @AppStorage (which stores its String rawValue).
//

import Foundation

extension UUID: @retroactive RawRepresentable {
    public init?(rawValue: String) { self.init(uuidString: rawValue) }
    public var rawValue: String { uuidString }
}
