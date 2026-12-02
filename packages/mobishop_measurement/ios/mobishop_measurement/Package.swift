// swift-tools-version: 5.9
import PackageDescription
let package = Package(
  name: "mobishop_measurement",
  platforms: [.iOS(.v15)],
  products: [.library(name: "mobishop-measurement", targets: ["mobishop_measurement"])],
  dependencies: [
    .package(url: "https://github.com/facebook/facebook-ios-sdk", exact: "18.1.1"),
    .package(url: "https://github.com/firebase/firebase-ios-sdk", exact: "12.19.0"),
    .package(name: "FlutterFramework", path: "../FlutterFramework")
  ],
  targets: [.target(name: "mobishop_measurement", dependencies: [
    .product(name: "FacebookCore", package: "facebook-ios-sdk"),
    .product(name: "FirebaseCore", package: "firebase-ios-sdk"),
    .product(name: "FirebasePerformance", package: "firebase-ios-sdk"),
    .product(name: "FlutterFramework", package: "FlutterFramework")
  ])]
)
