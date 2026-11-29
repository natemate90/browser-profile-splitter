import Foundation

struct LiveBrave: Equatable {
    let pid: pid_t
    let appPath: String
}

struct RunningBrave: Equatable {
    let pid: pid_t
    let copy: BraveCopy

    var live: LiveBrave { LiveBrave(pid: pid, appPath: copy.appPath) }
}
