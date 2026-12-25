
import SwiftUI
import Charts

// MARK: - Model

struct Meatball: Identifiable, Hashable {
    let id = UUID()
    let seed: Int
    let imageNumber: Int
    var isPinned: Bool = false
}

struct ScorePoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Int
}

// MARK: - View Model

class MeatballViewModel: ObservableObject {

    @Published var meatballs: [Meatball] = []
    @Published var meatballValues: [UUID: Int] = [:]
    @Published var meatballColors: [UUID: Color] = [:]
    @Published var scoreHistory: [UUID: [ScorePoint]] = [:]

    private var timer: Timer?
    private var nextSeed = 0

    // Independent playback position for every meatball.
    private var walkPositions: [UUID: Int] = [:]

    init() {
        loadMoreMeatballs(count: 20)

        timer = Timer.scheduledTimer(
            withTimeInterval: 3.0,
            repeats: true
        ) { [weak self] _ in
            self?.generateValues()
        }
    }

    deinit {
        timer?.invalidate()
    }


    // MARK: - Deterministic Walk Assignment

    private func walk(for meatball: Meatball) -> [Int]? {
        guard !walks.isEmpty else {
            return nil
        }

        // Meatball #1 uses walk 0, #2 uses walk 1, etc.
        // Assignment repeats every 100 meatballs.
        let index = meatball.seed % walks.count

        return walks[index]
    }

    // MARK: - Score Scaling

    private func scaledScore(
        _ rawValue: Int,
        for meatball: Meatball
    ) -> Int {

        let value = min(900, max(100, rawValue))

        // First 50 meatballs have lower scores.
        if meatball.seed < 50 {

            let normalized = Double(value - 100) / 800.0

            return 100 + Int(normalized * 350)
        }

        // Later meatballs use the full range.
        return value
    }

    // MARK: - Generate Scores
    private func generateValue(seed: Int) -> Int {
        let time = Date().timeIntervalSince1970
        let period10: Double = seed % 5 == 0 ? 4 : 0
        let period13: Double = seed % 7 == 0 ? 2 : 0
        let period17: Double = seed % 11 == 0 ? 5 : 0
        let period19: Double = seed % 2 == 0 ? 3 : 0
        let period23: Double = seed % 3 == 0 ? 2 : 0
        let sinSum = period10 * sin(time / 10) +
            period13 * sin(time / 13) +
            period17 * sin(time / 17) +
            period19 * sin(time / 19) +
            period23 * sin(time / 23)
        let baseline = seed * (seed % 2) +
            (seed % 3) +
            seed * (seed % 5) +
            (seed % 29) +
            (seed % 11) +
            seed
        let base = Double(baseline) + sinSum
        return Int(abs(base.truncatingRemainder(dividingBy: 1000)))
    }

    func generateValues() {

        let now = Date()

        withAnimation(.easeInOut(duration: 0.7)) {

            for meatball in meatballs {

                let newValue: Int

                if let walk = walk(for: meatball),
                   !walk.isEmpty {

                    let oldPosition =
                        walkPositions[meatball.id] ?? 0

                    let newPosition =
                        (oldPosition + 1) % walk.count

                    walkPositions[meatball.id] = newPosition

                    let rawValue = walk[newPosition] + generateValue(seed: meatball.seed)

                    newValue = scaledScore(
                        rawValue,
                        for: meatball
                    )

                } else {

                    // Deterministic fallback.
                    newValue = 100 + (
                        (meatball.seed * 137) % 800
                    )
                }

                let oldValue =
                    meatballValues[meatball.id] ?? newValue

                meatballValues[meatball.id] = newValue

                if newValue > oldValue {
                    meatballColors[meatball.id] = .green
                } else if newValue < oldValue {
                    meatballColors[meatball.id] = .red
                } else {
                    meatballColors[meatball.id] = .primary
                }

                scoreHistory[meatball.id, default: []].append(
                    ScorePoint(
                        date: now,
                        value: newValue
                    )
                )

                if let count = scoreHistory[meatball.id]?.count,
                   count > 100 {
                    scoreHistory[meatball.id]?.removeFirst()
                }
            }
        }
    }

    // MARK: - Infinite Scrolling

    func loadMoreMeatballs(count: Int = 20) {

        let newMeatballs = (0..<count).map { _ -> Meatball in

            let seed = nextSeed
            nextSeed += 1

            return Meatball(
                seed: seed,
                imageNumber: (seed % 17) + 1
            )
        }

        meatballs.append(contentsOf: newMeatballs)

        for meatball in newMeatballs {

            let rawValue = walk(for: meatball)?.first
                ?? (100 + ((meatball.seed * 137) % 800))

            let value = scaledScore(
                rawValue,
                for: meatball
            )

            walkPositions[meatball.id] = 0

            meatballValues[meatball.id] = value
            meatballColors[meatball.id] = .primary

            scoreHistory[meatball.id] = [
                ScorePoint(
                    date: Date(),
                    value: value
                )
            ]
        }
    }

    // MARK: - Pinning

    func togglePin(meatball: Meatball) {

        guard let index = meatballs.firstIndex(
            where: { $0.id == meatball.id }
        ) else {
            return
        }

        withAnimation(
            .spring(response: 0.45, dampingFraction: 0.75)
        ) {

            meatballs[index].isPinned.toggle()

            // Pinned meatballs appear first.
            meatballs.sort {

                if $0.isPinned != $1.isPinned {
                    return $0.isPinned
                }

                return $0.seed < $1.seed
            }
        }
    }

    // MARK: - Helpers

    func value(for meatball: Meatball) -> Int {
        meatballValues[meatball.id] ?? 0
    }

    func color(for meatball: Meatball) -> Color {
        meatballColors[meatball.id] ?? .primary
    }

    func history(for meatball: Meatball) -> [ScorePoint] {
        scoreHistory[meatball.id] ?? []
    }

    func imageName(for meatball: Meatball) -> String {
        "meatball\(meatball.imageNumber)"
    }
}

// MARK: - Main View

struct ContentView: View {

    @StateObject private var viewModel = MeatballViewModel()
    @State private var selectedMeatball: Meatball?

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {

        NavigationStack {

            ScrollView {

                LazyVGrid(columns: columns, spacing: 18) {

                    ForEach(viewModel.meatballs) { meatball in

                        MeatballCard(
                            meatball: meatball,
                            viewModel: viewModel,
                            onTap: {
                                selectedMeatball = meatball
                            }
                        )
                        .id(meatball.id)

                        // Load more when approaching the end.
                        .onAppear {

                            if meatball.id ==
                                viewModel.meatballs.suffix(5).first?.id {

                                viewModel.loadMoreMeatballs()
                            }
                        }
                    }
                }
                .padding()
                .animation(
                    .spring(
                        response: 0.45,
                        dampingFraction: 0.8
                    ),
                    value: viewModel.meatballs
                )
            }
            .navigationTitle("Meatball App")

            .sheet(item: $selectedMeatball) { meatball in

                MeatballDetailView(
                    meatball: meatball,
                    viewModel: viewModel
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
    }
}

// MARK: - Meatball Card

struct MeatballCard: View {

    let meatball: Meatball

    @ObservedObject var viewModel: MeatballViewModel

    let onTap: () -> Void

    var body: some View {

        VStack(spacing: 12) {

            Button(action: onTap) {

                VStack(spacing: 10) {

                    Image(viewModel.imageName(for: meatball))
                        .resizable()
                        .scaledToFit()
                        .frame(height: 95)

                    Text("Meatball #\(meatball.seed + 1)")
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Text("\(viewModel.value(for: meatball))")
                        .font(.title2.bold())
                        .foregroundStyle(
                            viewModel.color(for: meatball)
                        )
                        .contentTransition(.numericText())
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                viewModel.togglePin(meatball: meatball)
            } label: {

                Image(
                    systemName: meatball.isPinned
                        ? "pin.fill"
                        : "pin"
                )
                .font(.title3)
                .foregroundStyle(
                    meatball.isPinned ? .blue : .secondary
                )
                .rotationEffect(
                    .degrees(meatball.isPinned ? -25 : 0)
                )
            }
            .buttonStyle(.plain)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.secondarySystemBackground))
        )
        .overlay {

            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(
                    meatball.isPinned
                        ? Color.blue.opacity(0.6)
                        : Color.clear,
                    lineWidth: 2
                )
        }
    }
}

// MARK: - Animated Chart Vector

struct AnimatableVector: VectorArithmetic {

    var values: [Double]

    var magnitudeSquared: Double {
        values.reduce(0) { $0 + $1 * $1 }
    }

    static var zero: AnimatableVector {
        AnimatableVector(
            values: Array(repeating: 0, count: 100)
        )
    }

    static func + (
        lhs: AnimatableVector,
        rhs: AnimatableVector
    ) -> AnimatableVector {

        AnimatableVector(
            values: zip(lhs.values, rhs.values).map(+)
        )
    }

    static func - (
        lhs: AnimatableVector,
        rhs: AnimatableVector
    ) -> AnimatableVector {

        AnimatableVector(
            values: zip(lhs.values, rhs.values).map(-)
        )
    }

    mutating func scale(by rhs: Double) {
        values = values.map { $0 * rhs }
    }
}

// MARK: - Animated Line Shape

struct AnimatedLineShape: Shape {

    var values: AnimatableVector

    var animatableData: AnimatableVector {
        get { values }
        set { values = newValue }
    }

    func path(in rect: CGRect) -> Path {

        var path = Path()

        guard values.values.count > 1 else {
            return path
        }

        for (index, value) in values.values.enumerated() {

            let x = rect.width * CGFloat(index) /
                CGFloat(values.values.count - 1)

            let y = rect.height * (1 - CGFloat(value))

            let point = CGPoint(x: x, y: y)

            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }

        return path
    }
}

// MARK: - Detail Sheet

struct MeatballDetailView: View {

    let meatball: Meatball

    @ObservedObject var viewModel: MeatballViewModel

    private var chartValues: [Int] {
        viewModel.history(for: meatball).map(\.value)
    }

    private var chartMinimum: Double {

        let minimum = Double(chartValues.min() ?? 0)
        let maximum = Double(chartValues.max() ?? 100)

        let padding = max(5, (maximum - minimum) / 10)

        return max(0, minimum - padding)
    }

    private var chartMaximum: Double {

        let minimum = Double(chartValues.min() ?? 0)
        let maximum = Double(chartValues.max() ?? 100)

        let padding = max(5, (maximum - minimum) / 10)

        return maximum + padding
    }

    private var normalizedChartValues: [Double] {

        let values = chartValues

        guard !values.isEmpty else {
            return Array(repeating: 0.5, count: 100)
        }

        let range = max(1, chartMaximum - chartMinimum)

        // Resample to exactly 100 points.
        return (0..<100).map { index in

            let position =
                Double(index) * Double(values.count - 1) / 99

            let lower = Int(position)
            let upper = min(lower + 1, values.count - 1)

            let fraction = position - Double(lower)

            let interpolated =
                Double(values[lower]) * (1 - fraction) +
                Double(values[upper]) * fraction

            return min(
                1,
                max(
                    0,
                    (interpolated - chartMinimum) / range
                )
            )
        }
    }

    var body: some View {

        NavigationStack {

            ScrollView {

                VStack(spacing: 24) {

                    // Large meatball image.
                    Image(viewModel.imageName(for: meatball))
                        .resizable()
                        .scaledToFit()
                        .frame(height: 180)
                        .padding(.top, 20)

                    // Large score.
                    VStack(spacing: 6) {

                        Text("CURRENT")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)

                        Text("\(viewModel.value(for: meatball))")
                            .font(
                                .system(
                                    size: 58,
                                    weight: .bold,
                                    design: .rounded
                                )
                            )
                            .foregroundStyle(
                                viewModel.color(for: meatball)
                            )
                            .contentTransition(.numericText())
                            .animation(
                                .easeInOut,
                                value: viewModel.value(for: meatball)
                            )
                    }

                    // Score chart.
                    VStack(alignment: .leading, spacing: 12) {

                        Text("History")
                            .font(.title2.bold())

                        Chart {
                            // Empty chart used for axes and layout.
                        }
                        .frame(height: 220)
                        .chartYScale(
                            domain: chartMinimum...chartMaximum
                        )
                        .chartOverlay { proxy in

                            GeometryReader { geometry in

                                if #available(iOS 17.0, *) {

                                    if let plotFrame = proxy.plotFrame {

                                        let frame = geometry[plotFrame]

                                        AnimatedLineShape(
                                            values: AnimatableVector(
                                                values: normalizedChartValues
                                            )
                                        )
                                        .stroke(
                                            .blue,
                                            style: StrokeStyle(
                                                lineWidth: 2.5,
                                                lineCap: .round,
                                                lineJoin: .round
                                            )
                                        )
                                        .frame(
                                            width: frame.width,
                                            height: frame.height
                                        )
                                        .position(
                                            x: frame.midX,
                                            y: frame.midY
                                        )
                                        .animation(
                                            .easeInOut(duration: 0.7),
                                            value: normalizedChartValues
                                        )
                                    }

                                } else {
                                    // Fallback on earlier versions.
                                }
                            }
                        }
                    }
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color(.secondarySystemBackground))
                    )

                    // Pin button.
                    Button {

                        viewModel.togglePin(meatball: meatball)

                    } label: {

                        Label(
                            meatball.isPinned
                                ? "Unpin Meatball"
                                : "Pin Meatball",
                            systemImage: "pin.fill"
                        )
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.blue)
                        .foregroundStyle(.white)
                        .clipShape(
                            RoundedRectangle(cornerRadius: 12)
                        )
                    }
                }
                .padding()
            }
            .navigationTitle(
                "Meatball #\(meatball.seed + 1)"
            )
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
