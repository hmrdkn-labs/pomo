import ActivityKit
import AppIntents
import PomoLive
import PomoUI
import SwiftUI
import WidgetKit

/// The running block on the Lock Screen and in the Dynamic Island. The views are in `PomoLive`.
struct BlockLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PomoActivityAttributes.self) { context in
            LiveActivityLockScreen(content: context.state, isStale: context.isStale) {
                PauseButton(content: context.state)
            }
            .activityBackgroundTint(ActivityPalette.ground)
            .activitySystemActionForegroundColor(ActivityPalette.ink)
        } dynamicIsland: { context in
            let content = context.state, isStale = context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LiveActivityDigits(content: content, isStale: isStale)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if !content.isOver(isStale: isStale) { PauseButton(content: content) }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    LiveActivityFoot(content: content, isStale: isStale)
                }
            } compactLeading: {
                LiveActivityGlyph(content: content, isStale: isStale)
            } compactTrailing: {
                LiveActivityCompactTime(content: content, isStale: isStale)
            } minimal: {
                LiveActivityMinimal(content: content, isStale: isStale)
            }
            .keylineTint(content.tint(isStale: isStale))
        }
    }
}

private struct PauseButton: View {
    var content: LiveActivityContent

    var body: some View {
        if content.paused {
            Button(intent: ResumeBlockIntent(blockId: content.blockId)) { LiveActivityButtonLabel(paused: true) }
                .buttonStyle(.plain)
        } else {
            Button(intent: PauseBlockIntent(blockId: content.blockId)) { LiveActivityButtonLabel(paused: false) }
                .buttonStyle(.plain)
        }
    }
}
