import BoarCore
import SwiftUI

/// The questions waiting their turn, above the input (android `QueueStrip`, adam Dec 3: "more beautiful, no emoji"): a card
/// with the count and the note, Merge and the bin, then one row each with its place in a small round badge and a close
/// icon to take it out. They run one at a time after the answer in progress.
struct QueueStrip: View {
    let chat: ChatController
    @Environment(\.palette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Waiting: \(chat.queued.count)")
                        .font(.boar("mono.xs").bold())
                        .foregroundStyle(Color(palette.textAccentEmerald))
                    Text("They run one at a time, after this answer.")
                        .font(.boar("ui.caption"))
                        .foregroundStyle(Color(palette.textMuted))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Merge the waiting questions into one (two or more), and clear the queue.
                if chat.queued.count >= 2 {
                    Button(action: chat.mergeQueue) {
                        Text("Merge")
                            .font(.boar("ui.caption").bold())
                            .foregroundStyle(Color(palette.textAccentCyan))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .overlay(Capsule().stroke(Color(palette.cyanBorder), lineWidth: 1))
                            .frame(minHeight: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Merge into one question")
                    #if os(macOS)
                    .help("Merge into one question")
                    #endif
                }
                Button(action: chat.clearQueue) {
                    Label("Clear queue", icon: Symbols.delete)
                        .labelStyle(.iconOnly)
                        .foregroundStyle(Color(palette.textMuted))
                        .frame(minWidth: 32, minHeight: 32)
                }
                .buttonStyle(.plain)
                #if os(macOS)
                .help("Clear queue")
                #endif
            }
            ForEach(Array(chat.queued.enumerated()), id: \.element.id) { index, prompt in
                Rectangle()
                    .fill(Color(palette.borderSubtle))
                    .frame(height: 1)
                    .padding(.trailing, 8)
                HStack(spacing: 10) {
                    Text(verbatim: "\(index + 1)")
                        .font(.boar("mono.xs").bold())
                        .foregroundStyle(Color(palette.textAccentEmerald))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color(palette.emeraldBgSubtle)))
                        .overlay(Circle().stroke(Color(palette.emeraldBorder), lineWidth: 1))
                    Text(prompt.text)
                        .font(.boar("ui.caption"))
                        .foregroundStyle(Color(palette.textPrimary))
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { chat.removeQueued(prompt.id) } label: {
                        Label("Remove from the queue", icon: Symbols.close)
                            .labelStyle(.iconOnly)
                            .font(.system(size: 12))
                            .foregroundStyle(Color(palette.textDim))
                            .frame(minWidth: 32, minHeight: 32)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 6)
        .background(shape.fill(Color(palette.bgCard)))
        .overlay(shape.stroke(Color(palette.borderSubtle), lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
    }
}
