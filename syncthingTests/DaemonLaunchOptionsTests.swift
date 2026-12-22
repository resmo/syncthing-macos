import Foundation
import Testing

struct DaemonLaunchOptionsTests {
    @Test func argumentsAppendExtraArgumentsSplitByWhitespace() {
        #expect(DaemonLaunchOptions.arguments(extra: "  --verbose   --foo=bar ")
            == ["--no-browser", "--no-restart", "--logfile=default", "--verbose", "--foo=bar"])
        #expect(DaemonLaunchOptions.arguments(extra: nil) == ["--no-browser", "--no-restart", "--logfile=default"])
    }

    @Test func proxyOffClearsInheritedProxyButKeepsTheRest() {
        var base = Dictionary(uniqueKeysWithValues: DaemonLaunchOptions.proxyVariables.map { ($0, "inherited") })
        base["PATH"] = "/usr/bin"
        let environment = DaemonLaunchOptions.environment(base: base, useProxy: false, proxyURL: "socks5://ignored")
        for name in DaemonLaunchOptions.proxyVariables {
            #expect(environment[name] == nil, "\(name) should be removed")
        }
        #expect(environment["PATH"] == "/usr/bin")
        #expect(environment["STNOUPGRADE"] == "true")
    }

    @Test func enabledProxyIsSetAndLocalhostBypassed() {
        let environment = DaemonLaunchOptions.environment(base: [:], useProxy: true, proxyURL: " socks5://127.0.0.1:7890\n")
        #expect(environment["all_proxy"] == "socks5://127.0.0.1:7890")
        #expect(environment["ALL_PROXY"] == "socks5://127.0.0.1:7890")
        #expect(environment["no_proxy"] == "127.0.0.1,localhost")
        #expect(environment["NO_PROXY"] == "127.0.0.1,localhost")
    }

    @Test func bypassHostsAreAddedWithoutDuplicates() {
        let base = ["no_proxy": "example.com, localhost", "NO_PROXY": "127.0.0.1,localhost"]
        let environment = DaemonLaunchOptions.environment(base: base, useProxy: true, proxyURL: "http://proxy:3128")
        #expect(environment["no_proxy"] == "example.com,localhost,127.0.0.1")
        #expect(environment["NO_PROXY"] == "127.0.0.1,localhost")
    }

    @Test(arguments: [(true, ""), (false, "socks5://127.0.0.1:7890")])
    func disabledOrEmptyProxyRemovesProxyVariables(useProxy: Bool, proxyURL: String) {
        let base = ["all_proxy": "a", "https_proxy": "h", "no_proxy": "n", "NO_PROXY": "n"]
        let environment = DaemonLaunchOptions.environment(base: base, useProxy: useProxy, proxyURL: proxyURL)
        for name in base.keys {
            #expect(environment[name] == nil, "\(name) should be removed")
        }
    }

    @Test func priorityFallsBackToBackground() {
        #expect(DaemonPriority(storedValue: nil) == .background)
        #expect(DaemonPriority(storedValue: "turbo") == .background)
        #expect(DaemonPriority(storedValue: "default") == .normal)
        #expect(DaemonPriority(storedValue: "utility").qualityOfService == .utility)
    }
}
