import SwiftUI

/// SwiftUI APIs that exist only on iPhone/iPad, with their Mac counterpart, so each screen writes one line.
extension View {
    /// Inline (small) navigation title on iPhone; the Mac's window toolbar has one title style.
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// The grouped list with rounded sections on iPhone; the inset list on the Mac.
    func groupedListStyle() -> some View {
        #if os(iOS)
        listStyle(.insetGrouped)
        #else
        listStyle(.inset)
        #endif
    }

    /// A picker that opens its own page on iPhone and a pop-up menu on the Mac.
    func drillDownPickerStyle() -> some View {
        #if os(iOS)
        pickerStyle(.navigationLink)
        #else
        pickerStyle(.menu)
        #endif
    }

    /// Grouped forms everywhere: the iPhone look on iOS, the System Settings look on the Mac (instead of label columns).
    func groupedFormStyle() -> some View {
        formStyle(.grouped)
    }

    /// Tight spacing between list sections (iPhone only; the Mac list has no section gaps to tighten).
    func compactSectionSpacing() -> some View {
        #if os(iOS)
        listSectionSpacing(.compact)
        #else
        self
        #endif
    }
}

extension SearchFieldPlacement {
    /// The search field always visible under the title on iPhone; the toolbar's field on the Mac.
    static var alwaysVisible: SearchFieldPlacement {
        #if os(iOS)
        .navigationBarDrawer(displayMode: .always)
        #else
        .toolbar
        #endif
    }
}

extension ToolbarItemPlacement {
    /// The leading edge of the bar (top-left on iPhone, before the title on the Mac).
    static var leadingBar: ToolbarItemPlacement {
        #if os(iOS)
        .topBarLeading
        #else
        .navigation
        #endif
    }
}

extension Color {
    /// The screen's base background (white / black on iPhone, the window background on the Mac).
    static var baseBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    /// The primary text color as a fill.
    static var labelColor: Color {
        #if canImport(UIKit)
        Color(uiColor: .label)
        #else
        Color(nsColor: .labelColor)
        #endif
    }
}
