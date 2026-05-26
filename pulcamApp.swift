//
//  pulcamApp.swift
//  pulcam
//
//  Created by Tsiny Zhang on 5/8/26.
//

import SwiftUI
import CoreData

/// 应用主入口
@main
struct PulcamApp: App {
    /// Core Data 持久化控制器（用于数据存储）
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            // 应用主界面，将 Core Data 上下文注入环境
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
