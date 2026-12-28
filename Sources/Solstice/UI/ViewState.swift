import SwiftUI

// Select the native property wrapper explicitly. Some Command Line Tools ship
// SwiftUI's newer @State macro declaration without its SwiftUIMacros plugin.
typealias ViewState<Value> = SwiftUI.State<Value>
