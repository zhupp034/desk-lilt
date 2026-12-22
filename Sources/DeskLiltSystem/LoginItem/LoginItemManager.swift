import Foundation
import ServiceManagement

@MainActor
package enum LoginItemStatus: Equatable {
    case enabled
    case disabled
    case requiresApproval
}

@MainActor
package enum LoginItemManager {
    package static var status: LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .enabled:
            return .enabled
        case .requiresApproval:
            return .requiresApproval
        default:
            return .disabled
        }
    }

    package static var isEnabled: Bool {
        status == .enabled
    }

    package static var requiresApproval: Bool {
        status == .requiresApproval
    }

    @discardableResult
    package static func setEnabled(_ enabled: Bool) -> Result<LoginItemStatus, Error> {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                let current = SMAppService.mainApp.status
                if current == .enabled || current == .requiresApproval {
                    try SMAppService.mainApp.unregister()
                }
            }
            return .success(status)
        } catch {
            return .failure(error)
        }
    }

    package static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
