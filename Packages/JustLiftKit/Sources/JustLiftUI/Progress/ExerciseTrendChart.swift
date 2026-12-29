import Charts
import JustLiftKit
import SwiftUI

/// Best estimated 1RM per workout over time (AC-14).
struct ExerciseTrendChart: View {
    let name: String
    let trend: [TrendPoint]
    let height: CGFloat

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Chart {
            ForEach(Array(trend.enumerated()), id: \.offset) { _, point in
                if trend.count > 1 {
                    LineMark(
                        x: .value("Date", point.date),
                        y: .value("Estimated 1RM (kg)", point.estimatedOneRepMaxKg)
                    )
                    .interpolationMethod(.monotone)
                }
                PointMark(
                    x: .value("Date", point.date),
                    y: .value("Estimated 1RM (kg)", point.estimatedOneRepMaxKg)
                )
                .accessibilityLabel(point.date.formatted(.dateTime.day().month(.abbreviated)))
                .accessibilityValue("\(DisplayFormat.number(point.estimatedOneRepMaxKg)) kilograms")
            }
        }
        .foregroundStyle(Theme.Colors.accent)
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let kg = value.as(Double.self) { Text(DisplayFormat.number(kg)) }
                }
            }
        }
        .frame(height: dynamicTypeSize.isAccessibilitySize ? height * 1.3 : height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Estimated one rep max trend for \(name)")
        .accessibilityValue(summary)
    }

    /// "From 100 kg on 3 Nov to 116.7 kg on 29 Dec, 6 workouts"
    private var summary: String {
        guard let first = trend.first, let last = trend.last else { return "" }
        let day = Date.FormatStyle.dateTime.day().month(.abbreviated)
        if trend.count == 1 {
            return "\(DisplayFormat.number(first.estimatedOneRepMaxKg)) kilograms on \(first.date.formatted(day)), 1 workout"
        }
        return "From \(DisplayFormat.number(first.estimatedOneRepMaxKg)) kilograms on \(first.date.formatted(day)) "
            + "to \(DisplayFormat.number(last.estimatedOneRepMaxKg)) kilograms on \(last.date.formatted(day)), \(trend.count) workouts"
    }
}
