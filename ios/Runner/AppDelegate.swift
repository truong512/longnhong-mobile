import Flutter
import UIKit
import HealthKit
import os.log

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let healthStore = HKHealthStore()
  private var backgroundEngine: FlutterEngine?

  // Types we care about for background delivery
  private var sampleTypes: [HKSampleType] {
    var types: Set<HKSampleType> = []
    if let steps = HKObjectType.quantityType(forIdentifier: .stepCount) { types.insert(steps) }
    if let activeEnergy = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) { types.insert(activeEnergy) }
    if let distance = HKObjectType.quantityType(forIdentifier: .distanceWalkingRunning) { types.insert(distance) }
    if let heartRate = HKObjectType.quantityType(forIdentifier: .heartRate) { types.insert(heartRate) }
    if let height = HKObjectType.quantityType(forIdentifier: .height) { types.insert(height) }
    if let weight = HKObjectType.quantityType(forIdentifier: .bodyMass) { types.insert(weight) }
    if let bmi = HKObjectType.quantityType(forIdentifier: .bodyMassIndex) { types.insert(bmi) }
    return Array(types)
  }

  // MARK: - App lifecycle
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    setupMethodChannel()
    configureHealthKitBackgroundDelivery()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // Re-register on becoming active in case permissions changed
  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    configureHealthKitBackgroundDelivery()
  }

  // MARK: - HealthKit Background Delivery
  private func configureHealthKitBackgroundDelivery() {
    guard HKHealthStore.isHealthDataAvailable() else {
      os_log("Health data not available on this device", type: .info)
      return
    }

    // Request only read permissions. Actual permission UI should be triggered from Flutter via the health plugin.
    let readTypes = Set(sampleTypes)
    healthStore.requestAuthorization(toShare: nil, read: readTypes) { [weak self] granted, error in
      if let error = error {
        os_log("HealthKit auth error: %{public}@", type: .error, String(describing: error))
      }
      if granted {
        self?.registerObserversAndBackgroundDelivery()
      } else {
        os_log("HealthKit read permissions not granted", type: .info)
      }
    }
  }

  private func registerObserversAndBackgroundDelivery() {
    for type in sampleTypes {
      // Enable background delivery
      healthStore.enableBackgroundDelivery(for: type, frequency: .immediate) { success, error in
        if let error = error {
          os_log("Enable background delivery failed for %{public}@ error=%{public}@", type: .error, type.identifier, String(describing: error))
        } else {
          os_log("Background delivery enabled for %{public}@ -> %{public}@", type: .info, type.identifier, String(success))
        }
      }

      // Register observer queries
      let observer = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completionHandler, error in
        if let error = error {
          os_log("ObserverQuery error for %{public}@ error=%{public}@", type: .error, type.identifier, String(describing: error))
          completionHandler()
          return
        }
        self?.handleBackgroundUpdate(for: type, completion: completionHandler)
      }
      healthStore.execute(observer)
    }
  }

  private func handleBackgroundUpdate(for type: HKSampleType, completion: @escaping () -> Void) {
    guard let quantityType = type as? HKQuantityType else {
      completion()
      return
    }

    // Fetch only new samples since last anchor
    let anchorKey = "hk_anchor_\(quantityType.identifier)"
    let previousAnchor = loadAnchor(forKey: anchorKey)
    let anchoredQuery = HKAnchoredObjectQuery(type: quantityType, predicate: nil, anchor: previousAnchor, limit: HKObjectQueryNoLimit) {
      [weak self] _, samplesOrNil, deletedOrNil, newAnchor, error in
      if let error = error {
        os_log("Anchored query error for %{public}@ error=%{public}@", type: .error, quantityType.identifier, String(describing: error))
        completion()
        return
      }

      let newSamples = samplesOrNil ?? []
      let deleted = deletedOrNil ?? []
      self?.saveAnchor(newAnchor, forKey: anchorKey)

      // Notify Flutter via MethodChannel for a lightweight sync without blocking HealthKit completion.
      completion()
      self?.notifyFlutterOfBackgroundUpdate()
      os_log("HealthKit update for %{public}@ -> added=%{public}d deleted=%{public}d", type: .info, quantityType.identifier, newSamples.count, deleted.count)
    }
    healthStore.execute(anchoredQuery)
  }

  // MARK: - Anchor persistence
  private func saveAnchor(_ anchor: HKQueryAnchor?, forKey key: String) {
    guard let anchor = anchor else { return }
    do {
      let data = try NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true)
      UserDefaults.standard.set(data, forKey: key)
    } catch {
      os_log("Failed to archive HKQueryAnchor for %{public}@", type: .error, key)
    }
  }

  private func loadAnchor(forKey key: String) -> HKQueryAnchor? {
    guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
    do {
      if let anchor = try NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data) {
        return anchor
      }
    } catch {
      os_log("Failed to unarchive HKQueryAnchor for %{public}@", type: .error, key)
    }
    return nil
  }

  // MARK: - Flutter MethodChannel
  private var backgroundChannel: FlutterMethodChannel?

  private func setupMethodChannel() {
    guard let controller = window?.rootViewController as? FlutterViewController else { return }
    backgroundChannel = FlutterMethodChannel(name: "app.longnhong/health_background", binaryMessenger: controller.binaryMessenger)
  }

  private func notifyFlutterOfBackgroundUpdate() {
    // Deliver updates regardless of app state (active, background, or terminated).
    if let channel = backgroundChannel {
      channel.invokeMethod("healthkitBackgroundUpdate", arguments: nil)
      return
    }

    // If app has no active engine (terminated/background), start a headless engine and notify Dart
    let engine = FlutterEngine(name: "health_background_engine", project: nil)
    engine.run(withEntrypoint: "backgroundMain")
    GeneratedPluginRegistrant.register(with: engine)
    backgroundEngine = engine
    let messenger = engine.binaryMessenger
    let channel = FlutterMethodChannel(name: "app.longnhong/health_background", binaryMessenger: messenger)
    // Give the Dart side a brief moment to set up its handler
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
      channel.invokeMethod("healthkitBackgroundUpdate", arguments: nil)
    }
  }
}
