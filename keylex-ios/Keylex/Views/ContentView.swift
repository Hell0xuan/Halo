import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: KeylexStore

    var body: some View {
        TabView(selection: $store.selectedTab) {
            StudyView()
                .tabItem {
                    Label("学习", systemImage: "rectangle.stack")
                }
                .tag(0)

            VocabularyView()
                .tabItem {
                    Label("词库", systemImage: "book.closed")
                }
                .tag(1)

            OverviewView()
                .tabItem {
                    Label("概览", systemImage: "slider.horizontal.3")
                }
                .tag(2)
        }
        .tint(KeylexTheme.accent)
    }
}
