import Foundation

struct PatientTodayResponse: Codable {
    let startUtc: String
    let endUtc: String
    let doseEvents: [DoseEvent]

    struct DoseEvent: Codable, Identifiable {
        let id: String
        let plannedAt: String
        let takenAt: String?
        let status: String
        let schedule: DoseSchedule
    }

    struct DoseSchedule: Codable {
        let id: String?
        let timeOfDay: String
        let daysOfWeekMask: Int
        let dosesPerTime: Int
        let medication: Medication
    }

    struct Medication: Codable {
        let id: String
        let name: String
        let remainingCount: Int?
        let isActive: Bool
        let instructions: String?
    }
}

struct TakeDoseResponse: Codable {
    let doseEvent: PatientTodayResponse.DoseEvent
}
