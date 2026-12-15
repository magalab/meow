import Foundation
import Testing
#if MEOW_VOICE
@testable import Miao
#else
@testable import Meow
#endif

@Suite("CalendarHolidayTests")
@MainActor
struct CalendarHolidayTests {
    @Test("2027 Chinese statutory holidays and makeup workdays match State Council schedule")
    func verifies2027StatutorySchedule() {
        let service = CalendarService.shared

        // New Year's Day: Jan 1 - Jan 3
        #expect(service.statutoryDayStatus(year: 2027, month: 1, day: 1) == .holidayOff)
        #expect(service.statutoryDayStatus(year: 2027, month: 1, day: 3) == .holidayOff)
        #expect(service.statutoryDayStatus(year: 2027, month: 1, day: 4) == nil)

        // Spring Festival: Feb 5 - Feb 13 off; Jan 31 & Feb 14 makeup workdays
        #expect(service.statutoryDayStatus(year: 2027, month: 1, day: 31) == .makeupWorkday)
        #expect(service.statutoryDayStatus(year: 2027, month: 2, day: 5) == .holidayOff)
        #expect(service.statutoryDayStatus(year: 2027, month: 2, day: 13) == .holidayOff)
        #expect(service.statutoryDayStatus(year: 2027, month: 2, day: 14) == .makeupWorkday)

        // Qingming: Apr 3 - Apr 5
        #expect(service.statutoryDayStatus(year: 2027, month: 4, day: 3) == .holidayOff)
        #expect(service.statutoryDayStatus(year: 2027, month: 4, day: 5) == .holidayOff)

        // Labour Day: May 1 - May 5 off; May 8 makeup workday
        #expect(service.statutoryDayStatus(year: 2027, month: 5, day: 1) == .holidayOff)
        #expect(service.statutoryDayStatus(year: 2027, month: 5, day: 5) == .holidayOff)
        #expect(service.statutoryDayStatus(year: 2027, month: 5, day: 8) == .makeupWorkday)

        // Dragon Boat & Mid-Autumn
        #expect(service.statutoryDayStatus(year: 2027, month: 6, day: 9) == .holidayOff)
        #expect(service.statutoryDayStatus(year: 2027, month: 9, day: 15) == .holidayOff)

        // National Day: Oct 1 - Oct 7 off; Sep 26 & Oct 9 makeup workdays
        #expect(service.statutoryDayStatus(year: 2027, month: 9, day: 26) == .makeupWorkday)
        #expect(service.statutoryDayStatus(year: 2027, month: 10, day: 1) == .holidayOff)
        #expect(service.statutoryDayStatus(year: 2027, month: 10, day: 7) == .holidayOff)
        #expect(service.statutoryDayStatus(year: 2027, month: 10, day: 9) == .makeupWorkday)
    }

    @Test("Month grid days carry statutory status for 2027 Spring Festival")
    func monthDaysExposeStatutoryStatus() {
        let feb2027 = CalendarService.shared.monthDays(year: 2027, month: 2)
        let feb5 = feb2027.first { $0.isCurrentMonth && $0.day == 5 }
        let feb14 = feb2027.first { $0.isCurrentMonth && $0.day == 14 }
        let feb15 = feb2027.first { $0.isCurrentMonth && $0.day == 15 }

        #expect(feb5?.statutoryStatus == .holidayOff)
        #expect(feb14?.statutoryStatus == .makeupWorkday)
        #expect(feb15?.statutoryStatus == nil)
    }
}
