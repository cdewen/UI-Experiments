//
//  Chart.swift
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

struct ChartView: View {
    
    @State private var selectedDays = 7
    @State private var isExpanded = false

    private let options = [7, 30, 90]
    private let animation = Animation.easeOut(duration: 0.2)
    
    private var chartData: [RevenuePoint] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let startDate = calendar.date(byAdding: .day, value: -90, to: today) ?? today
        let span = max(revenue.count - 1, 1)

        return revenue.enumerated().map { index, value in
            let dayOffset = Int((Double(index) * 90.0 / Double(span)).rounded())
            let date = calendar.date(byAdding: .day, value: dayOffset, to: startDate) ?? today
            return RevenuePoint(date: date, revenue: value)
        }
    }
    
    private var visibleData: [RevenuePoint] {
        Array(chartData.suffix(selectedDays))
    }

    private var totalVisibleRevenue: Int {
        visibleData
            .map(\.revenue)
            .reduce(0, +)
    }
    
    private var visibleXDomain: ClosedRange<Date> {
        let today = Calendar.current.startOfDay(for: Date())
        let firstDate = visibleData.first?.date ?? today
        let lastDate = visibleData.last?.date ?? firstDate

        return firstDate...lastDate
    }
    
    var body: some View {
        VStack {
            HStack {
                HStack(spacing: 4) {
                    Text("Last")
                        .fontWeight(.medium)

                    HStack(spacing: isExpanded ? 12 : 0) {
                        ForEach(options, id: \.self) { option in
                            let isVisible = isExpanded || option == selectedDays
                            
                            Text("\(option)")
                                .fontWeight(.medium)
                                .foregroundColor(selectedDays == option ? .primary : .gray)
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
                        .foregroundStyle(.gray)
                        .opacity(isExpanded ? 0 : 1)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(animation) {
                        isExpanded.toggle()
                    }
                }
                
                Spacer()
            }
            
            Chart(visibleData) { point in
                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Revenue", point.revenue)
                )
                .foregroundStyle(.green)
                .lineStyle(StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.catmullRom)
            }
            .transaction { $0.animation = nil }
            .chartXScale(domain: visibleXDomain)
            .chartYScale(domain: .automatic(includesZero: false))
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: [visibleXDomain.lowerBound, visibleXDomain.upperBound]) { value in
                    AxisValueLabel(
                        format: .dateTime.month(.abbreviated).day(),
                        anchor: value.index == 0 ? .topLeading : .topTrailing
                    )
                }
            }
            .frame(width: 300, height: 150)
            
            Divider()
            
            HStack {
                VStack(alignment: .leading) {
                    Text("Revenue")
                        .font(.headline)
                        .foregroundStyle(.gray)

                    Text(
                        totalVisibleRevenue,
                        format: .currency(code: "USD").precision(.fractionLength(0))
                    )
                        .font(.title3)
                        .fontWeight(.bold)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(totalVisibleRevenue)))
                }
                
                Spacer()
                
                VStack { }
            }
        }
        .padding()
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 10)
        .fontDesign(.rounded)
        .fixedSize()
    }
}

#Preview {
    ChartView()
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
