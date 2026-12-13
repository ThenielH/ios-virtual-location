import AVFoundation
import CoreLocation
import Foundation

private final class SilentAudioController: @unchecked Sendable {
    private let audioQueue = DispatchQueue(label: "org.pinlock.audio-keepalive", qos: .utility)
    private let interruptionQueue = OperationQueue()
    private var audioEngine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var isActive = false
    private var interruptionObserver: NSObjectProtocol?

    init() {
        interruptionQueue.name = "org.pinlock.audio-interruption"
        interruptionQueue.maxConcurrentOperationCount = 1
        interruptionQueue.underlyingQueue = audioQueue
    }

    deinit {
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func setActive(_ active: Bool) {
        audioQueue.async {
            guard active != self.isActive else { return }
            self.isActive = active
            if active {
                self.startOnQueue()
            } else {
                self.stopOnQueue()
            }
        }
    }

    private func startOnQueue() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            if interruptionObserver == nil {
                interruptionObserver = NotificationCenter.default.addObserver(
                    forName: AVAudioSession.interruptionNotification,
                    object: session,
                    queue: interruptionQueue
                ) { [weak self] note in
                    guard let typeVal = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                          let type = AVAudioSession.InterruptionType(rawValue: typeVal),
                          type == .ended
                    else { return }
                    self?.audioQueue.async { [weak self] in
                        self?.restartOnQueueIfActive()
                    }
                }
            }

            let engine = AVAudioEngine()
            let player = AVAudioPlayerNode()
            engine.attach(player)

            guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1),
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100)
            else { return }
            buffer.frameLength = 44_100

            engine.connect(player, to: engine.mainMixerNode, format: format)
            engine.mainMixerNode.outputVolume = 0.0
            try engine.start()
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()

            audioEngine = engine
            playerNode = player
        } catch {
            // Silent audio failure is non-fatal; location updates continue.
        }
    }

    private func restartOnQueueIfActive() {
        guard isActive else { return }
        stopOnQueue()
        startOnQueue()
    }

    private func stopOnQueue() {
        playerNode?.stop()
        audioEngine?.stop()
        playerNode = nil
        audioEngine = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

@MainActor
final class BackgroundKeepAlive: NSObject, CLLocationManagerDelegate {
    var onLocationSample: ((CLLocation) -> Void)?
    var onLocationError: ((Error) -> Void)?
    var onAuthorizationChange: ((CLAuthorizationStatus) -> Void)?

    private let locationManager = CLLocationManager()
    private let audioController = SilentAudioController()
    private var isKeepingAlive = false
    private var refreshTask: Task<Void, Never>?

    var authorizationStatus: CLAuthorizationStatus {
        locationManager.authorizationStatus
    }

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = kCLDistanceFilterNone
        locationManager.activityType = .other
        locationManager.pausesLocationUpdatesAutomatically = false
    }

    deinit {
        refreshTask?.cancel()
        audioController.setActive(false)
    }

    func forceRefreshRealLocation() {
        refreshTask?.cancel()
        locationManager.stopUpdatingLocation()
        refreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let self else { return }
            self.locationManager.activityType = .other
            self.locationManager.desiredAccuracy = kCLLocationAccuracyBest
            self.locationManager.distanceFilter = kCLDistanceFilterNone
            let auth = self.locationManager.authorizationStatus
            if auth == .authorizedAlways || auth == .authorizedWhenInUse {
                self.locationManager.startUpdatingLocation()
            }
        }
    }

    func requestLocationPermission() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            locationManager.startUpdatingLocation()
            locationManager.requestAlwaysAuthorization()
        case .authorizedAlways:
            locationManager.startUpdatingLocation()
        default:
            break
        }
    }

    func setKeepAliveActive(_ active: Bool) {
        guard active != isKeepingAlive else { return }
        isKeepingAlive = active
        audioController.setActive(active)

        if active {
            startBackgroundLocationUpdates()
        } else {
            stopBackgroundLocationUpdates()
        }
    }

    private func startBackgroundLocationUpdates() {
        requestLocationPermission()
        if locationManager.authorizationStatus == .authorizedAlways
            || locationManager.authorizationStatus == .authorizedWhenInUse
        {
            locationManager.activityType = .otherNavigation
            locationManager.allowsBackgroundLocationUpdates = true
            locationManager.startUpdatingLocation()
        }
    }

    private func stopBackgroundLocationUpdates() {
        locationManager.allowsBackgroundLocationUpdates = false
        locationManager.activityType = .other
        if locationManager.authorizationStatus == .authorizedAlways
            || locationManager.authorizationStatus == .authorizedWhenInUse
        {
            locationManager.startUpdatingLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.onAuthorizationChange?(status)
            if status == .authorizedWhenInUse {
                self.locationManager.requestAlwaysAuthorization()
                self.locationManager.startUpdatingLocation()
            } else if status == .authorizedAlways {
                if self.isKeepingAlive {
                    self.locationManager.allowsBackgroundLocationUpdates = true
                }
                self.locationManager.startUpdatingLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor [weak self] in
            self?.onLocationSample?(latest)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            self?.onLocationError?(error)
        }
    }
}
