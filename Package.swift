// swift-tools-version: 6.1
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
  name: "ZeroBugs",
  platforms: [
    .iOS(.v15)
  ],
  products: [
    // Products define the executables and libraries a package produces, making them visible to other packages.
    .library(
      name: "ZeroBugs",
      targets: ["ZeroBugs"]
    )
  ],
  dependencies: [
    .package(
      url: "https://github.com/stationhead/stationhead-icons.git",
      from: "0.1.11"
    )
  ],
  targets: [
    // Targets are the basic building blocks of a package, defining a module or a test suite.
    // Targets can depend on other targets in this package and products from dependencies.
    .target(
      name: "ZeroBugs",
      dependencies: [
        .product(name: "StationheadDesignSystem", package: "stationhead-icons")
      ]
    ),
    .testTarget(
      name: "ZeroBugsTests",
      dependencies: ["ZeroBugs"]
    ),
  ]
)
