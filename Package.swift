// swift-tools-version: 6.0

import Foundation
import PackageDescription

// `IssueReportingTestSupport` is a `type:.dynamic` library product. SwiftPM
// auto-materialises every `.dynamic` product of every reachable package into
// any `--build-tests` / `swift test` build plan, regardless of whether any
// specific target depends on it — the convention is that the test-process
// startup will `dlopen` the dynamic library to register the
// swift-testing / XCTest reporter bridge. On targets with no dynamic-loader
// (e.g. `wasm32-unknown-wasip1` today), the auto-link step fails with:
//
//   error: dynamic libraries are unsupported for target 'wasm32-unknown-wasip1'
//   Linking libIssueReportingTestSupport.wasm
//
// even when the consumer carefully platform-conditions its own dep on the
// product to non-WASI. The auto-link happens at the resolved-package level,
// so the owning manifest is the only place a consumer can suppress it from.
//
// `#if os(WASI)` doesn't work here — `Package.swift` is compiled on the host,
// which is never WASI. Use an env-var signal that the WASM-targeting
// consumer sets at build time. The default (env var unset) is identical to
// upstream: the dynamic product is declared and auto-built into test bundles.
//
// Set `XCTEST_DYNAMIC_OVERLAY_SUPPRESS_DYNAMIC_TEST_SUPPORT=1` in the
// environment of the `swift build --swift-sdk wasm` / `swift test` invocation
// to drop the dynamic product (and its build/test target chain) from the
// resolved package.
let suppressDynamicTestSupport =
  ProcessInfo.processInfo.environment["XCTEST_DYNAMIC_OVERLAY_SUPPRESS_DYNAMIC_TEST_SUPPORT"] == "1"

var products: [PackageDescription.Product] = [
  .library(name: "IssueReporting", targets: ["IssueReporting"]),
  .library(name: "XCTestDynamicOverlay", targets: ["XCTestDynamicOverlay"]),
]
if !suppressDynamicTestSupport {
  products.append(
    .library(
      name: "IssueReportingTestSupport",
      type: .dynamic,
      targets: ["IssueReportingTestSupport"]
    )
  )
}

var targets: [PackageDescription.Target] = [
  .target(
    name: "IssueReportingPackageSupport"
  ),
  .target(
    name: "IssueReporting",
    dependencies: [
      "IssueReportingPackageSupport"
    ]
  ),
  .target(
    name: "XCTestDynamicOverlay",
    dependencies: ["IssueReporting"]
  ),
]
// `IssueReportingTestSupport` (build target) and the test targets that depend
// on it are also suppressed under the same flag — they would otherwise be
// unbuildable on a dlopen-less target for the same reason.
if !suppressDynamicTestSupport {
  targets.append(contentsOf: [
    .target(
      name: "IssueReportingTestSupport",
      dependencies: [
        "IssueReportingPackageSupport"
      ]
    ),
    .testTarget(
      name: "IssueReportingTests",
      dependencies: [
        "IssueReporting",
        "IssueReportingTestSupport",
      ]
    ),
    .testTarget(
      name: "IssueReportingTestsNoSupport",
      dependencies: [
        "IssueReporting"
      ]
    ),
    .testTarget(
      name: "XCTestDynamicOverlayTests",
      dependencies: [
        "IssueReportingTestSupport",
        "XCTestDynamicOverlay",
      ]
    ),
  ])
}

let package = Package(
  name: "xctest-dynamic-overlay",
  platforms: [
    .iOS(.v13),
    .macOS(.v10_15),
    .tvOS(.v13),
    .watchOS(.v6),
  ],
  products: products,
  targets: targets,
  swiftLanguageModes: [.v6]
)

#if os(macOS)
  package.dependencies.append(contentsOf: [
    .package(url: "https://github.com/apple/swift-docc-plugin", from: "1.0.0"),
    .package(url: "https://github.com/swiftwasm/carton", from: "1.0.0"),
  ])
  package.targets.append(
    .executableTarget(
      name: "WasmTests",
      dependencies: [
        "IssueReporting"
      ]
    )
  )
#endif
