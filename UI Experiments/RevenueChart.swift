//
//  RevenueChart.swift
//  UI Experiments
//
//  Created by Carter Ewen on 5/6/26.
//

import SwiftUI
import Charts

struct RevenuePoint: Identifiable {
    let date: Date
    let revenue: Int

    var id: Date { date }
}

private struct RenderedRevenuePoint: Identifiable {
    let id: Int
    let date: Date
    let revenue: Double
}

struct RevenueChartView: View {
    
    @State private var selectedDays = 7
    @State private var isExpanded = false
    @State private var selectedDate: Date?

    private let options = [7, 30, 90]
    private let animation = Animation.smooth(duration: 0.4)
    
    private var chartData: [RevenuePoint] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let startDate = calendar.date(byAdding: .day, value: -(revenue.count - 1), to: today) ?? today

        return revenue.enumerated().map { index, value in
            let date = calendar.date(byAdding: .day, value: index, to: startDate) ?? today
            return RevenuePoint(date: date, revenue: value)
        }
    }
    
    private var visibleData: [RevenuePoint] {
        Array(chartData.suffix(selectedDays))
    }

    /// Always draws the line with the same 90 stable points. For shorter ranges,
    /// the extra points sit directly on the segments between real daily values.
    private var renderedData: [RenderedRevenuePoint] {
        guard visibleData.count > 1 else {
            return visibleData.enumerated().map { index, point in
                RenderedRevenuePoint(
                    id: index,
                    date: point.date,
                    revenue: Double(point.revenue)
                )
            }
        }

        let renderedPointCount = revenue.count
        let lastRenderedIndex = renderedPointCount - 1
        let lastVisibleIndex = visibleData.count - 1

        // Give every real day an exact slot so sharp corners are preserved.
        let anchorSlots = visibleData.indices.map { index in
            Int(
                (Double(index) * Double(lastRenderedIndex) / Double(lastVisibleIndex))
                    .rounded()
            )
        }

        return (0..<renderedPointCount).map { slot in
            let upperAnchor = anchorSlots.firstIndex(where: { $0 >= slot }) ?? lastVisibleIndex
            let lowerAnchor = max(upperAnchor - 1, 0)

            if anchorSlots[upperAnchor] == slot || lowerAnchor == upperAnchor {
                let point = visibleData[upperAnchor]
                return RenderedRevenuePoint(
                    id: slot,
                    date: point.date,
                    revenue: Double(point.revenue)
                )
            }

            let lowerPoint = visibleData[lowerAnchor]
            let upperPoint = visibleData[upperAnchor]
            let lowerSlot = anchorSlots[lowerAnchor]
            let upperSlot = anchorSlots[upperAnchor]
            let progress = Double(slot - lowerSlot) / Double(upperSlot - lowerSlot)

            let dateInterval = upperPoint.date.timeIntervalSince(lowerPoint.date)
            let revenueDelta = Double(upperPoint.revenue - lowerPoint.revenue)

            return RenderedRevenuePoint(
                id: slot,
                date: lowerPoint.date.addingTimeInterval(dateInterval * progress),
                revenue: Double(lowerPoint.revenue) + revenueDelta * progress
            )
        }
    }

    private var totalVisibleRevenue: Int {
        visibleData
            .map(\.revenue)
            .reduce(0, +)
    }

    private var displayedRevenue: Int {
        guard let snappedSelectedDate else { return totalVisibleRevenue }
        return visibleData.first(where: { $0.date == snappedSelectedDate })?.revenue ?? totalVisibleRevenue
    }

    private var visibleXDomain: ClosedRange<Date> {
        let today = Calendar.current.startOfDay(for: Date())
        let firstDate = visibleData.first?.date ?? today
        let lastDate = visibleData.last?.date ?? firstDate

        return firstDate...lastDate
    }

    private var snappedSelectedDate: Date? {
        guard let selectedDate else { return nil }
        return visibleData.min {
            abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate))
        }?.date
    }

    var body: some View {
        VStack(alignment: .leading) {
            
            if let snappedSelectedDate {
                Text(snappedSelectedDate, format: .dateTime.month(.abbreviated).day())
                    .fontWeight(.medium)
                    .monospacedDigit()
            } else {
                HStack(spacing: 4) {
                    Text("Last")
                        .fontWeight(.medium)

                    HStack(spacing: isExpanded ? 8 : 0) {
                        ForEach(options, id: \.self) { option in
                            let isVisible = isExpanded || option == selectedDays
                            
                                Text("\(option)")
                                    .fontWeight(.medium)
                                    .foregroundColor(selectedDays == option ? .primary : .secondary)
                                .fixedSize(horizontal: true, vertical: false)
                                .opacity(isVisible ? 1 : 0)
                                .scaleEffect(isVisible ? 1 : 0.8)
                                .frame(width: isVisible ? nil : 0)
                                .clipped()
                                .onTapGesture {
                                    withAnimation(animation) {
                                        if isExpanded {
                                            selectedDays = option
                                            isExpanded = false
                                        } else if option == selectedDays {
                                            isExpanded = true
                                        }
                                    }
                                }
                        }
                    }
                    .padding(.horizontal, isExpanded ? 8 : 0)
                    .animation(animation, value: isExpanded)

                    Text("days")
                        .fontWeight(.medium)

                        Image(systemName: "chevron.right")
                            .font(.footnote)
                            .fontWeight(.bold)
                            .foregroundStyle(.tertiary)
                            .opacity(isExpanded ? 0 : 1)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(animation) {
                        isExpanded.toggle()
                    }
                }
            }
            
            VStack(spacing: 4) {
                Chart {
                    ForEach(renderedData) { point in
                        LineMark(
                            x: .value("Date", point.date),
                            y: .value("Revenue", point.revenue)
                        )

                        .lineStyle(StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    }

                    if let snappedSelectedDate {
                        RuleMark(x: .value("Selected Date", snappedSelectedDate))
                            .foregroundStyle(.secondary)
                            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                    }
                }
                .foregroundStyle(.green)
                .chartXScale(domain: visibleXDomain)
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxis(.hidden)
                .chartXAxis(.hidden)
                .chartXSelection(value: $selectedDate)
                .frame(height: 128)

                HStack(spacing: 0) {
                    ZStack(alignment: .leading) {
                        Text(visibleXDomain.lowerBound, format: .dateTime.month(.abbreviated).day())
                            .id(visibleXDomain.lowerBound)
                            .transition(.blurReplace)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    ZStack(alignment: .trailing) {
                        Text(visibleXDomain.upperBound, format: .dateTime.month(.abbreviated).day())
                            .id(visibleXDomain.upperBound)
                            .transition(.blurReplace)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .frame(width: 300, height: 150)
            
            Divider()
            
            VStack(alignment: .leading) {
                Text("Revenue")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                Text(
                    displayedRevenue,
                    format: .currency(code: "USD").precision(.fractionLength(0))
                )
                    .font(.title3)
                    .fontWeight(.bold)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(displayedRevenue)))
                    .animation(.easeOut(duration: 0.1), value: displayedRevenue)
            }
        }
        .padding()
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .secondary.opacity(0.5), radius: 10)
        .fontDesign(.rounded)
        .fixedSize()
    }
}

#Preview {
    RevenueChartView()
}

let revenue: [Int] = [
    60000,
    60707,
    60843,
    61686,
    63316,
    63366,
    63415,
    65096,
    66047,
    65884,
    66633,
    66475,
    66316,
    66794,
    65332,
    64040,
    63794,
    63142,
    63685,
    63128,
    62117,
    63696,
    63753,
    64073,
    63051,
    62821,
    63181,
    62405,
    63003,
    62723,
    62720,
    62438,
    64366,
    64613,
    63921,
    64922,
    64083,
    64531,
    63027,
    62092,
    62529,
    63454,
    63868,
    64024,
    64013,
    62942,
    62554,
    62400,
    63611,
    64180,
    62854,
    63405,
    63319,
    62970,
    63780,
    64968,
    66066,
    65571,
    65553,
    66111,
    67249,
    67077,
    67170,
    66435,
    65618,
    66609,
    68090,
    68285,
    69448,
    70034,
    69713,
    70298,
    71943,
    72170,
    73839,
    71741,
    72741,
    73079,
    73070,
    73412,
    71884,
    71946,
    72527,
    74117,
    73911,
    73443,
    73252,
    74336,
    74891,
    74675
]
