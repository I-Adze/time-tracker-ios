//
//  TagRepair.swift
//  Focus
//
//  Ensures every Tag has a distinct uuid. Idempotent: on a healthy store it
//  makes no changes. Reassigns fresh UUIDs to any tags that share one (which
//  can happen for rows migrated in when the uuid property was first added,
//  since the schema default is evaluated once for all existing rows).
//

import Foundation
import SwiftData

@MainActor
func repairDuplicateTagUUIDs(_ context: ModelContext) {
    guard let tags = try? context.fetch(FetchDescriptor<Tag>()) else { return }
    var seen = Set<UUID>()
    var changed = false
    for tag in tags {
        if seen.contains(tag.uuid) {
            tag.uuid = UUID()
            changed = true
        }
        seen.insert(tag.uuid)
    }
    if changed {
        try? context.save()
    }
}
