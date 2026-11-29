import SwiftUI

/// A grey block that pulses while a page loads (src/components/ui/skeleton.tsx: `animate-pulse rounded-md bg-muted`).
/// `width` is points, or nil to fill the row; `fraction` takes a share of the row instead, like `w-1/3`.
struct SkeletonBlock: View {
  var height: CGFloat
  var width: CGFloat?
  var fraction: CGFloat?
  var radius: CGFloat = Radius.md

  var body: some View {
    if let fraction {
      GeometryReader { proxy in block.frame(width: proxy.size.width * fraction) }.frame(height: height)
    } else {
      block.frame(width: width, height: height).frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
  }

  private var block: some View {
    RoundedRectangle(cornerRadius: radius).fill(Palette.muted).frame(height: height)
  }
}

/// Pulses its content as Tailwind's `animate-pulse` does (opacity 1 → 0.5 → 1 over 2 s), and holds still when the
/// person has asked for less motion. Read out once as 読み込み中 (`role=status` with the sr-only `common.loading`).
struct SkeletonPage<Content: View>: View {
  @ViewBuilder var content: Content
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var dimmed = false

  var body: some View {
    content
      .opacity(dimmed ? 0.5 : 1)
      .onAppear {
        guard !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { dimmed = true }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(L("common.loading"))
      .accessibilityAddTraits(.updatesFrequently)
  }
}

/// The page shown while the saved data is read, shaped like the page being opened (typle-r #408: PracticeLoading,
/// DashboardLoading, EditorLoading).
struct LoadingPage: View {
  var route: Route

  var body: some View {
    SkeletonPage {
      switch route {
      case .practice: PracticeLoading()
      case .home, .welcome: DashboardLoading()
      case .newList, .editList, .createPack, .editPack: EditorLoading()
      default: ListLoading()
      }
    }
    .background(Palette.page)
  }
}

/// src/components/Practice/PracticeLoading.tsx: the practice card and the word card, with the list column on wide screens.
private struct PracticeLoading: View {
  var body: some View {
    GeometryReader { proxy in
      let wide = proxy.size.width >= 900
      ScrollView {
        HStack(alignment: .top, spacing: 24) {
          VStack(spacing: 24) {
            VStack(spacing: 24) {
              HStack {
                SkeletonBlock(height: 28, fraction: 1 / 3)
                Spacer()
                SkeletonBlock(height: 36, width: 112)
              }
              SkeletonBlock(height: 12)
              VStack(spacing: 12) {
                SkeletonBlock(height: 40, width: 320)
                SkeletonBlock(height: 20, width: 160)
              }
              .frame(maxWidth: .infinity).padding(.vertical, 24)
              SkeletonBlock(height: 48)
            }
            .padding(wide ? 32 : 20).card()
            VStack(alignment: .leading, spacing: 12) {
              SkeletonBlock(height: 20, width: 128)
              ForEach(0..<3, id: \.self) { _ in SkeletonBlock(height: 36) }
            }
            .padding(20).card()
          }
          if wide {
            VStack(alignment: .leading, spacing: 16) {
              SkeletonBlock(height: 36)
              ForEach(0..<5, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 6) {
                  SkeletonBlock(height: 16, fraction: 3 / 4)
                  SkeletonBlock(height: 14, fraction: 1 / 2)
                }
              }
            }
            .padding(12).card().frame(width: 320)
          }
        }
        .frame(maxWidth: 1280)
        .padding(.horizontal, wide ? 48 : 20)
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
      }
    }
  }
}

/// src/components/Dashboard/DashboardLoading.tsx: heading and buttons, the continue card, the week's tiles and the trends.
private struct DashboardLoading: View {
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 44) {
        HStack(alignment: .bottom) {
          VStack(alignment: .leading, spacing: 8) {
            SkeletonBlock(height: 32, width: 224)
            SkeletonBlock(height: 16, width: 288)
          }
          Spacer()
          SkeletonBlock(height: 40, width: 128)
          SkeletonBlock(height: 40, width: 160)
        }
        SkeletonBlock(height: 112, radius: Radius.xl)
        section {
          LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
            ForEach(0..<4, id: \.self) { _ in SkeletonBlock(height: 96, radius: Radius.xl) }
          }
        }
        section {
          HStack(spacing: 16) { ForEach(0..<2, id: \.self) { _ in SkeletonBlock(height: 160, radius: Radius.xl) } }
        }
      }
      .padding(.horizontal, 64)
      .padding(.vertical, 56)
    }
  }

  private func section<Body: View>(@ViewBuilder _ body: () -> Body) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      SkeletonBlock(height: 24, width: 160)
      SkeletonBlock(height: 16, width: 256)
      body()
    }
  }
}

/// src/components/WordListEditorPage/EditorLoading.tsx: heading, three labelled fields, the word table and the buttons.
private struct EditorLoading: View {
  var body: some View {
    PageScroll {
      VStack(alignment: .leading, spacing: 8) {
        SkeletonBlock(height: 32, width: 192)
        SkeletonBlock(height: 16, width: 320)
      }
      ForEach(0..<3, id: \.self) { _ in
        VStack(alignment: .leading, spacing: 8) {
          SkeletonBlock(height: 16, width: 96)
          SkeletonBlock(height: 40)
        }
      }
      SkeletonBlock(height: 160)
      HStack(spacing: 8) {
        Spacer()
        SkeletonBlock(height: 40, width: 112)
        SkeletonBlock(height: 40, width: 96)
      }
    }
  }
}

/// Other pages: a heading and a list of rows (the shape of src/components/About/LicenseList.tsx's placeholder).
private struct ListLoading: View {
  var body: some View {
    PageScroll {
      VStack(alignment: .leading, spacing: 8) {
        SkeletonBlock(height: 32, width: 192)
        SkeletonBlock(height: 16, width: 320)
      }
      HStack {
        SkeletonBlock(height: 36, width: 288)
        Spacer()
        SkeletonBlock(height: 16, width: 96)
      }
      VStack(spacing: 0) {
        ForEach(0..<8, id: \.self) { index in
          if index > 0 { Hairline() }
          HStack {
            SkeletonBlock(height: 16, width: 192)
            Spacer()
            SkeletonBlock(height: 16, width: 64)
          }
          .padding(.horizontal, 16).padding(.vertical, 14)
        }
      }
      .card(radius: Radius.lg)
    }
  }
}
