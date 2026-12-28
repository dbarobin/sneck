import CryptoKit
import Foundation
import SneckHelperProtocol

/// Builds the shell script that installs the helper as root.
enum HelperInstallation {
    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func launchdPlist(requirement: String, userID: uid_t) throws -> Data {
        // The daemon's arguments live in a file only root can write, so a client cannot change them.
        let plist: [String: Any] = [
            "Label": HelperConstants.label,
            "ProgramArguments": [HelperConstants.toolPath, requirement, String(userID)],
            "MachServices": [HelperConstants.label: true],
            // Runs once at startup to undo a setting left over from a crash, then exits.
            "RunAtLoad": true,
        ]
        return try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
    }

    /// Copies the tool to a folder only root can write before checking it, so that it cannot be
    /// swapped between the check and the installation.
    static func script(tool: String, sha256: String, requirement: String, userID: uid_t) throws -> String {
        let plist = try launchdPlist(requirement: requirement, userID: userID).base64EncodedString()
        let label = HelperConstants.label, toolPath = HelperConstants.toolPath, plistPath = HelperConstants.plistPath
        return """
        set -e
        PATH=/usr/bin:/bin:/usr/sbin:/sbin
        work=$(mktemp -d /private/var/root/sneck.XXXXXX)
        trap 'rm -rf "$work"' EXIT
        cp \(shellQuoted(tool)) "$work/helper"
        echo "\(sha256)  $work/helper" | shasum -a 256 -c - >/dev/null
        echo \(plist) | base64 -D > "$work/plist"
        mkdir -p /Library/PrivilegedHelperTools
        launchctl bootout system/\(label) 2>/dev/null || true
        install -o root -g wheel -m 755 "$work/helper" \(toolPath)
        install -o root -g wheel -m 644 "$work/plist" \(plistPath)
        launchctl enable system/\(label)
        launchctl bootstrap system \(plistPath) || { sleep 1; launchctl bootstrap system \(plistPath); }
        """
    }

    static let uninstallScript = """
    PATH=/usr/bin:/bin:/usr/sbin:/sbin
    if [ -e \(HelperConstants.sleepMarkerPath) ]; then pmset -a disablesleep 0; fi
    launchctl bootout system/\(HelperConstants.label) 2>/dev/null
    rm -f \(HelperConstants.toolPath) \(HelperConstants.plistPath) \(HelperConstants.sleepMarkerPath)
    """

    static func shellQuoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func appleScriptQuoted(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
