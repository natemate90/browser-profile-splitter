import Foundation
@testable import SplitterCore

extension StopRequest {
    func waitUntilRequested() throws {
        while true {
            try pause(seconds: 3600)
        }
    }
}
