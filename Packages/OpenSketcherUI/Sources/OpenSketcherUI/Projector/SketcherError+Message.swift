import SketcherKit

extension SketcherError {
    /// Plain-language explanation shown to the user (SPEC §5).
    var userMessage: String {
        switch self {
        case .bluetoothOff:
            tr("Bluetooth is off. Turn it on in Settings or Control Centre, then try again.")
        case .bluetoothUnauthorized:
            tr("Open Sketcher isn't allowed to use Bluetooth. Allow it in Settings, then try again.")
        case .bluetoothUnsupported:
            tr("This device doesn't support the kind of Bluetooth the projector uses.")
        case .projectorNotFound:
            tr("Couldn't find the projector. Check that it's switched on and nearby. It can only talk to one device at a time, so close any other app that's connected to it.")
        case .connectionFailed:
            tr("Couldn't connect to the projector. Switch it off and on again, then retry.")
        case .characteristicNotFound:
            tr("Connected, but the projector didn't offer the expected data channel. Switch it off and on again, then retry.")
        case .notConnected:
            tr("The projector isn't connected.")
        case .disconnected:
            tr("The projector disconnected. Check that it's still switched on and nearby.")
        case .stalled:
            tr("The transfer stalled. Try again, or switch to Careful speed in Settings.")
        case .timedOut:
            tr("The projector didn't answer in time.")
        case .busy:
            tr("The projector is busy with another transfer.")
        }
    }
}
