import MacCareCore
import SwiftUI

struct TopProcessesCard: View {
    let groups: [ProcessGroup]

    @Environment(AppRouter.self) private var router
    @Environment(ProcessActionStore.self) private var actions

    var body: some View {
        Card {
            HStack {
                Text("Using the most CPU").font(.headline)
                Spacer()
                Button("Show all") { router.section = .processes }.buttonStyle(.link)
            }
            ForEach(groups) { group in
                Divider()
                row(group)
            }
        }
    }

    private func row(_ group: ProcessGroup) -> some View {
        HStack(spacing: Spacing.medium) {
            Button { router.showProcess(group.id) } label: {
                HStack(spacing: Spacing.small) {
                    ProcessIcon(group: group)
                    Text(group.name).lineLimit(1)
                    if let subtitle = group.subtitle {
                        Text(subtitle).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help(group.explanation)

            Text(Format.cpu(group.cpuPercent)).monospacedDigit().frame(width: 60, alignment: .trailing)
            Text(Format.memory(group.memory))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 80, alignment: .trailing)
            ProcessStopControl(group: group, actions: actions).frame(width: 60, alignment: .trailing)
        }
        .font(.callout)
    }
}
