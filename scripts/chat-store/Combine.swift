// Just enough of Combine for `chat-store-check.sh`. Linux only, never in the app.
import Foundation

public protocol ObservableObject: AnyObject {}

public final class AnyCancellable {
    private let stop: () -> Void
    init(_ stop: @escaping () -> Void) { self.stop = stop }
    public func cancel() { stop() }
    deinit { stop() }
}

/// As the real one: a sink hears the value there is at once, and each new one
/// just before it is set.
@propertyWrapper public struct Published<Value> {
    public final class Publisher {
        fileprivate var value: Value
        fileprivate var sinks: [UUID: (Value) -> Void] = [:]
        fileprivate init(_ value: Value) { self.value = value }

        public func sink(receiveValue: @escaping (Value) -> Void) -> AnyCancellable {
            let id = UUID()
            sinks[id] = receiveValue
            receiveValue(value)
            return AnyCancellable { [weak self] in self?.sinks[id] = nil }
        }
    }

    public let projectedValue: Publisher
    public init(wrappedValue: Value) { projectedValue = Publisher(wrappedValue) }
    public var wrappedValue: Value {
        get { projectedValue.value }
        nonmutating set {
            for sink in projectedValue.sinks.values { sink(newValue) }
            projectedValue.value = newValue
        }
    }
}
