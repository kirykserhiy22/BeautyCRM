//
//  DayTimelineView.swift
//  BeautyCRM
//
//  Шкала дня по годинах: на Головній і в Календарі.
//

import SwiftUI


struct DayTimelineView: View {

    let day: Date
    // Активні й завершені записи цього дня
    let appointments: [Appointment]
    let workingHours: DayTimeScale
    // «Мій час» цього дня: штрихований блок на всю ширину, тап — редагувати
    var myTime: [MyTimeBlock] = []
    var onSelectMyTime: (MyTimeBlock) -> Void = { _ in }
    let onSelect: (Appointment) -> Void
    let onMove: (Appointment, Date) -> Void
    // Запис тягнуть за межі робочого дня
    var onOutsideHours: () -> Void = {}
    var onDragActive: (Bool) -> Void = { _ in }
    // Стискати довгий вільний час у «Вільно 3 год». Зараз вимкнено: майстру зручніше
    // бачити повну погодинну шкалу робочого дня
    var compressesFreeTime = false

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager

    private struct Drag: Equatable {
        let id: UUID
        var startMinute: Int
        var isBeyondScale = false
    }

    private enum DragVerdict {
        case free, swap, blocked
    }

    // Під час перетягування шкала показує весь робочий день
    @State private var drag: Drag?

    private let hourHeight: CGFloat = 60
    private let labelWidth: CGFloat = 48
    private let topInset: CGFloat = 8
    // Висота стиснутого порожнього проміжку «Вільно 10:00–18:00»
    private let gapHeight: CGFloat = 44

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    private var localizedFree: String {
        localization.localizedString(for: "timeline.freeGap")
    }

    private var items: [TimelineItem] {
        appointments.map {
            DayTimelineLayout.item(id: $0.id, start: $0.startDate, durationMinutes: $0.duration)
        }
    }

    var body: some View {

        let items = items
        let compress = drag == nil && compressesFreeTime
        // Без перетягування — рамка робочого дня з налаштувань (і записи поза нею)
        let hours = hourRange(items, compact: drag == nil)
        // Під час перетягування — увесь день без стискання
        let gaps = compress ? DayTimelineLayout.freeGaps(items: items, hours: hours) : []
        let placements = DayTimelineLayout.placements(for: items)

        GeometryReader { geo in

            let laneWidth = max(geo.size.width - labelWidth, 0)

            ZStack(alignment: .topLeading) {

                ForEach(Array(hours), id: \.self) { hour in
                    // Години всередині стиснутого проміжку не малюємо
                    if !gaps.contains(where: { hour > $0.lowerBound && hour < $0.upperBound }) {
                        hourLine(hour, lowerHour: hours.lowerBound, gaps: gaps, width: geo.size.width)
                    }
                }

                ForEach(gaps, id: \.lowerBound) { gap in
                    gapRow(gap, lowerHour: hours.lowerBound, gaps: gaps, width: geo.size.width)
                }

                ForEach(myTime) { block in
                    myTimeBlock(block, hours: hours, gaps: gaps, laneWidth: laneWidth)
                }

                ForEach(appointments) { appointment in
                    if let item = items.first(where: { $0.id == appointment.id }),
                       let placement = placements[appointment.id] {
                        block(
                            appointment,
                            item: item,
                            placement: placement,
                            lowerHour: hours.lowerBound,
                            gaps: gaps,
                            laneWidth: laneWidth
                        )
                        .zIndex(drag?.id == appointment.id ? 1 : 0)
                    }
                }

                if Calendar.current.isDateInToday(day) {
                    // Раз на хвилину пересуває лінію «зараз»
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        nowLine(at: context.date, hours: hours, gaps: gaps, width: geo.size.width)
                    }
                    .allowsHitTesting(false)
                }
            }
        }
        .frame(height: y(minute: hours.upperBound * 60, lowerHour: hours.lowerBound, gaps: gaps) + topInset)
    }


    // MARK: - DRAG

    private func hourRange(_ items: [TimelineItem], compact: Bool) -> ClosedRange<Int> {
        // Вільний графік: під час перетягування рамка ширша на 3 години з кожного боку —
        // години лише рамка, тож запис можна перенести й раніше, й пізніше
        let margin = workingHours.isFlexible && !compact ? 3 * 60 : 0
        return DayTimelineLayout.hourRange(
            items: items,
            workStartMinute: max(workingHours.startMinute - margin, 0),
            workEndMinute: min(workingHours.endMinute + margin, 24 * 60),
            // Порожній ранок тепер стискається в «Вільно 9:00–11:00», тож шкала завжди з початку робочого дня
            startsAtFirstItem: false
        )
    }

    private func beginDrag(_ appointment: Appointment, item: TimelineItem) -> CGFloat {

        let items = items

        let grown = expandedShift(items: items, minute: item.startMinute)

        drag = Drag(id: appointment.id, startMinute: item.startMinute)
        onDragActive(true)

        return grown
    }

    // На скільки виростає шкала над хвилиною, коли стиснута стає повною (на весь день без стискань)
    private func expandedShift(items: [TimelineItem], minute: Int) -> CGFloat {
        let compact = hourRange(items, compact: true)
        let full = hourRange(items, compact: false)
        let gaps = compressesFreeTime ? DayTimelineLayout.freeGaps(items: items, hours: compact) : []
        return y(minute: minute, lowerHour: full.lowerBound, gaps: [])
            - y(minute: minute, lowerHour: compact.lowerBound, gaps: gaps)
    }

    private func updateDrag(item: TimelineItem, points: CGFloat) {

        guard let current = drag else {
            return
        }

        let hours = hourRange(items, compact: false)
        let duration = item.endMinute - item.startMinute

        // Вільний графік: без підказки «поза робочими годинами» — запис просто впирається в край шкали
        drag?.isBeyondScale = !workingHours.isFlexible && DayTimelineLayout.isBeyondScale(
            original: item.startMinute,
            dragPoints: points,
            pointsPerHour: hourHeight,
            duration: duration,
            hours: hours
        )

        let minute = DayTimelineLayout.snappedStart(
            original: item.startMinute,
            dragPoints: points,
            pointsPerHour: hourHeight,
            duration: duration,
            hours: hours
        )

        if minute != current.startMinute {
            drag?.startMinute = minute
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }

    private func endDrag(_ appointment: Appointment, item: TimelineItem, cancelled: Bool) -> CGFloat {

        // Шкала знову стискається: рахуємо так, ніби запис уже стоїть на новому місці
        var finalMinute = item.startMinute
        if let current = drag, !cancelled, !current.isBeyondScale {
            finalMinute = current.startMinute
        }
        let moved = items.map {
            $0.id == item.id
                ? TimelineItem(id: $0.id, startMinute: finalMinute, endMinute: finalMinute + item.endMinute - item.startMinute)
                : $0
        }
        let shrunk = expandedShift(items: moved, minute: finalMinute)

        if let current = drag, !cancelled {

            if current.isBeyondScale {
                onOutsideHours()
            } else if current.startMinute != item.startMinute,
                      let newStart = date(minute: current.startMinute, of: appointment) {
                onMove(appointment, newStart)
            }
        }

        drag = nil
        onDragActive(false)

        return shrunk
    }

    private func date(minute: Int, of appointment: Appointment) -> Date? {
        let calendar = Calendar.current
        return calendar.date(byAdding: .minute, value: minute, to: calendar.startOfDay(for: appointment.startDate))
    }

    // Що станеться, якщо відпустити запис тут: колір блока підказує заздалегідь
    private func verdict(_ appointment: Appointment, current: Drag) -> DragVerdict {

        guard !current.isBeyondScale,
              let start = date(minute: current.startMinute, of: appointment),
              let end = Calendar.current.date(byAdding: .minute, value: appointment.duration, to: start),
              start >= Date()
        else {
            return .blocked
        }

        guard AppointmentEngine.hasConflict(
            newStart: start,
            newEnd: end,
            existing: appointments,
            ignoring: appointment.id
        ) else {
            return .free
        }

        return AppointmentEngine.swapPlan(
            appointment: appointment,
            droppedAt: start,
            existingAppointments: appointments
        ) == nil ? .blocked : .swap
    }


    // MARK: - HOURS

    private func y(minute: Int, lowerHour: Int, gaps: [Range<Int>]) -> CGFloat {
        DayTimelineLayout.offset(
            minute: minute,
            lowerHour: lowerHour,
            gaps: gaps,
            hourHeight: hourHeight,
            gapHeight: gapHeight
        ) + topInset
    }

    // «Вільно 10:00–18:00» замість восьми порожніх годин
    private func gapRow(_ gap: Range<Int>, lowerHour: Int, gaps: [Range<Int>], width: CGFloat) -> some View {

        let top = y(minute: gap.lowerBound * 60, lowerHour: lowerHour, gaps: gaps)

        return HStack(spacing: 6) {
            Image(systemName: "moon.zzz")
                .font(.caption)
            Text(String(
                format: localizedFree,
                String(format: "%02d:00", gap.lowerBound),
                String(format: "%02d:00", gap.upperBound)
            ))
            .font(.caption.weight(.medium))
        }
        .foregroundColor(colors.textSecondary)
        .frame(width: max(width - labelWidth - 8, 0), height: gapHeight - 12)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(colors.divider, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
        .offset(x: labelWidth + 4, y: top + 6)
        .accessibilityIdentifier("timeline.freeGap")
    }

    private func hourLine(_ hour: Int, lowerHour: Int, gaps: [Range<Int>], width: CGFloat) -> some View {

        let top = y(minute: hour * 60, lowerHour: lowerHour, gaps: gaps)

        return ZStack(alignment: .topLeading) {

            Rectangle()
                .fill(colors.divider)
                .frame(width: max(width - labelWidth, 0), height: 1)
                .offset(x: labelWidth, y: top)

            Text(String(format: "%02d:00", hour))
                .font(.caption2)
                .monospacedDigit()
                .foregroundColor(colors.textSecondary)
                .offset(y: top - 7)
        }
    }


    // MARK: - APPOINTMENT

    // «Мій час»: у межах шкали; записи малюються поверх, тож накладку видно
    @ViewBuilder
    private func myTimeBlock(_ block: MyTimeBlock, hours: ClosedRange<Int>, gaps: [Range<Int>], laneWidth: CGFloat) -> some View {

        let dayStart = Calendar.current.startOfDay(for: day)
        let start = max(Int(block.start.timeIntervalSince(dayStart) / 60), hours.lowerBound * 60)
        let end = min(Int(block.end.timeIntervalSince(dayStart) / 60), hours.upperBound * 60)

        if end > start {
            let top = y(minute: start, lowerHour: hours.lowerBound, gaps: gaps)
            let height = max(y(minute: end, lowerHour: hours.lowerBound, gaps: gaps) - top - 2, 20)
            let title = block.note.isEmpty ? localization.localizedString(for: "myTime.title") : block.note
            let range = "\(AppFormatting.clock(block.start)) – \(AppFormatting.clock(block.end))"

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "cup.and.saucer")
                    .font(.caption)
                    .foregroundColor(colors.textSecondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(height >= 40 ? title : "\(title) · \(range)")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(colors.textPrimary)
                        .lineLimit(1)
                    if height >= 40 {
                        Text(range)
                            .font(.caption2)
                            .foregroundColor(colors.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(width: max(laneWidth - 2, 0), height: height, alignment: .topLeading)
            .background(
                ZStack {
                    colors.card
                    HatchPattern(color: colors.textMuted.opacity(0.35))
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(colors.textMuted.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            )
            .contentShape(Rectangle())
            .onTapGesture { onSelectMyTime(block) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("timeline.myTime")
            .offset(x: labelWidth, y: top + 1)
        }
    }

    private func block(
        _ appointment: Appointment,
        item: TimelineItem,
        placement: TimelinePlacement,
        lowerHour: Int,
        gaps: [Range<Int>],
        laneWidth: CGFloat
    ) -> some View {

        let columnWidth = laneWidth / CGFloat(placement.columnCount)
        let minutes = max(item.endMinute - item.startMinute, DayTimelineLayout.minimumVisualMinutes)
        let height = y(minute: item.startMinute + minutes, lowerHour: lowerHour, gaps: gaps)
            - y(minute: item.startMinute, lowerHour: lowerHour, gaps: gaps) - 2
        let isCompleted = appointment.status == .completed
        let services = appointment.services.map(\.serviceName).joined(separator: " · ")
        let timeRange = "\(AppFormatting.clock(appointment.startDate)) – \(AppFormatting.clock(appointment.endDate))"
        // Час у невисоких блоках: збоку, а у вузькій колонці — лише початок перед текстом
        let hasTimeLine = height >= 66
        let timeOnSide = !hasTimeLine && columnWidth >= 200
        let timePrefix = !hasTimeLine && !timeOnSide ? "\(AppFormatting.clock(appointment.startDate)) · " : ""

        let dragMinute = drag?.id == appointment.id ? drag?.startMinute : nil
        let dragVerdict = drag.flatMap { $0.id == appointment.id ? verdict(appointment, current: $0) : nil }
        let dragTint: Color? = switch dragVerdict {
        case .blocked: colors.danger
        case .swap: colors.warning
        default: nil
        }

        return HStack(spacing: 0) {

            Rectangle()
                .fill(dragTint ?? (isCompleted ? colors.textMuted : colors.buttonPrimary))
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 1) {

                if height >= 44 {
                    Text(appointment.clientName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(isCompleted ? colors.textSecondary : colors.textPrimary)
                        .lineLimit(1)

                    Text(timePrefix + services)
                        .font(.caption)
                        .foregroundColor(colors.textSecondary)
                        .lineLimit(1)
                } else {
                    Text("\(timePrefix)\(appointment.clientName) · \(services)")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(isCompleted ? colors.textSecondary : colors.textPrimary)
                        .lineLimit(1)
                }

                if hasTimeLine {
                    Text(timeRange)
                        .font(.caption2)
                        .foregroundColor(colors.textSecondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)

            Spacer(minLength: 0)

            if timeOnSide && dragMinute == nil {
                Text(timeRange)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundColor(colors.textSecondary)
                    .fixedSize()
                    .padding(.trailing, 8)
            }

            if isCompleted {
                Image(systemName: "checkmark")
                    .font(.caption2.weight(.bold))
                    .foregroundColor(colors.success)
                    .padding(.trailing, 8)
            }
        }
        .frame(width: max(columnWidth - 2, 0), height: height, alignment: .leading)
        .background(dragTint?.opacity(0.25) ?? (isCompleted ? colors.card : colors.cardSecondary))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .topTrailing) {
            if dragMinute != nil {
                Text(rangeText(startMinute: dragMinute ?? item.startMinute, minutes: item.endMinute - item.startMinute))
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(dragTint ?? colors.buttonPrimary))
                    .padding(3)
            }
        }
        .shadow(color: dragMinute == nil ? .clear : colors.shadow, radius: 8, y: 3)
        .overlay {
            TimelineDragGesture(
                canDrag: appointment.status == .active,
                onTap: { onSelect(appointment) },
                onBegan: { beginDrag(appointment, item: item) },
                onChanged: { updateDrag(item: item, points: $0) },
                onEnded: { endDrag(appointment, item: item, cancelled: $0) }
            )
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onSelect(appointment) }
        .accessibilityIdentifier("timeline.appointment")
        .offset(
            x: labelWidth + CGFloat(placement.column) * columnWidth,
            y: y(minute: dragMinute ?? item.startMinute, lowerHour: lowerHour, gaps: gaps) + 1
        )
    }

    private func rangeText(startMinute: Int, minutes: Int) -> String {
        let end = startMinute + minutes
        return String(
            format: "%02d:%02d – %02d:%02d",
            startMinute / 60, startMinute % 60,
            end / 60, end % 60
        )
    }


    // MARK: - NOW

    @ViewBuilder
    private func nowLine(at date: Date, hours: ClosedRange<Int>, gaps: [Range<Int>], width: CGFloat) -> some View {

        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)

        if minute >= hours.lowerBound * 60 && minute <= hours.upperBound * 60 {

            let top = y(minute: minute, lowerHour: hours.lowerBound, gaps: gaps)

            ZStack(alignment: .topLeading) {

                Rectangle()
                    .fill(colors.accent)
                    .frame(width: max(width - labelWidth, 0), height: 1.5)
                    .offset(x: labelWidth, y: top)

                Circle()
                    .fill(colors.accent)
                    .frame(width: 8, height: 8)
                    .offset(x: labelWidth - 4, y: top - 3.25)
            }
        }
    }
}
