import CoreAudio
import Foundation

/// Mutes every microphone and keeps it muted, even if an app turns it back up or a new one is connected.
@MainActor
final class MicrophoneMuter {
    /// Names of microphones that have no mute or volume control, called whenever they change
    var onUncontrollableChange: (([String]) -> Void)?
    
    private(set) var isMuting = false
    private var listeners: [(object: AudioObjectID, address: AudioObjectPropertyAddress, block: AudioObjectPropertyListenerBlock)] = []
    
    /// How each microphone was set before muting, by its permanent ID. Saved, so it survives a crash.
    private var previousSettings: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: "SystemMicPreviousSettings") as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "SystemMicPreviousSettings") }
    }
    
    func start() {
        guard !isMuting else { return }
        isMuting = true
        muteAll()
    }
    
    /// Gives every microphone its earlier setting back
    func stop() {
        guard isMuting else { return }
        isMuting = false
        removeListeners()
        let previous = previousSettings
        for microphone in Microphone.all() {
            guard let control = microphone.control, let value = previous[microphone.uid] else { continue }
            control.value = value
        }
        previousSettings = [:]
        onUncontrollableChange?([])
    }
    
    private func muteAll() {
        guard isMuting else { return }
        removeListeners()
        var uncontrollable: [String] = []
        var previous = previousSettings
        
        for microphone in Microphone.all() {
            guard let control = microphone.control else {
                if !microphone.isVirtual { uncontrollable.append(microphone.name) }
                continue
            }
            if control.value != control.mutedValue {
                if previous[microphone.uid] == nil { previous[microphone.uid] = control.value }
                control.value = control.mutedValue
            }
            listen(to: control.device, control.address) { [weak self] in
                guard self?.isMuting == true, control.value != control.mutedValue else { return }
                control.value = control.mutedValue
            }
        }
        previousSettings = previous
        listen(to: AudioObjectID(kAudioObjectSystemObject), Microphone.address(kAudioHardwarePropertyDevices)) { [weak self] in
            self?.muteAll()
        }
        onUncontrollableChange?(uncontrollable)
    }
    
    private func listen(to object: AudioObjectID, _ address: AudioObjectPropertyAddress, onChange: @escaping @MainActor () -> Void) {
        var address = address
        let block: AudioObjectPropertyListenerBlock = { _, _ in MainActor.assumeIsolated(onChange) }
        if AudioObjectAddPropertyListenerBlock(object, &address, .main, block) == noErr {
            listeners.append((object, address, block))
        }
    }
    
    private func removeListeners() {
        for var listener in listeners {
            AudioObjectRemovePropertyListenerBlock(listener.object, &listener.address, .main, listener.block)
        }
        listeners = []
    }
}

/// An audio input device
struct Microphone {
    /// The setting that silences a device: its mute switch, or its volume if it has none
    struct Control {
        let device: AudioDeviceID
        let address: AudioObjectPropertyAddress
        var isMuteSwitch: Bool { address.mSelector == kAudioDevicePropertyMute }
        var mutedValue: Double { isMuteSwitch ? 1 : 0 }
        
        var value: Double {
            get {
                if isMuteSwitch { return Double(Microphone.read(device, address, default: UInt32(0))) }
                return Double(Microphone.read(device, address, default: Float32(0)))
            }
            nonmutating set {
                var address = address
                if isMuteSwitch {
                    var number = UInt32(newValue)
                    AudioObjectSetPropertyData(device, &address, 0, nil, 4, &number)
                } else {
                    var number = Float32(newValue)
                    AudioObjectSetPropertyData(device, &address, 0, nil, 4, &number)
                }
            }
        }
    }
    
    let device: AudioDeviceID
    let uid: String
    let name: String
    let isVirtual: Bool
    let control: Control?
    
    static func all() -> [Microphone] {
        var address = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var devices = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &devices) == noErr else { return [] }
        return devices.compactMap(Microphone.init)
    }
    
    init?(device: AudioDeviceID) {
        var streams = Self.address(kAudioDevicePropertyStreams, scope: kAudioDevicePropertyScopeInput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &size) == noErr, size > 0 else { return nil }
        self.device = device
        uid = Self.readText(device, kAudioDevicePropertyDeviceUID) ?? "\(device)"
        name = Self.readText(device, kAudioObjectPropertyName) ?? "Microphone"
        let transport = Self.read(device, Self.address(kAudioDevicePropertyTransportType), default: UInt32(0))
        isVirtual = [kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate].contains(transport)
        
        control = [kAudioDevicePropertyMute, kAudioDevicePropertyVolumeScalar].lazy.compactMap { selector in
            var address = Self.address(selector, scope: kAudioDevicePropertyScopeInput)
            var isSettable: DarwinBoolean = false
            guard AudioObjectHasProperty(device, &address),
                  AudioObjectIsPropertySettable(device, &address, &isSettable) == noErr, isSettable.boolValue else { return nil }
            return Control(device: device, address: address)
        }.first
    }
    
    static func address(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    
    fileprivate static func read<Value: Numeric>(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress, default value: Value) -> Value {
        var address = address, value = value
        var size = UInt32(MemoryLayout<Value>.size)
        withUnsafeMutableBytes(of: &value) {
            _ = AudioObjectGetPropertyData(device, &address, 0, nil, &size, $0.baseAddress!)
        }
        return value
    }
    
    private static func readText(_ device: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector)
        var text: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &text) == noErr else { return nil }
        return text?.takeRetainedValue() as String?
    }
}
