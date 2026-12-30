import Foundation
import Quick
import Nimble
@testable import NextCaltrain

final class ServiceAlertSpec: AsyncSpec {
    override class func spec() {
        describe("ServiceAlert.fetchFromNetwork(session:)") {
            var status = 200
            var header = ""
            var entity = ""
            var fakeSession: FakeScheduleHTTPClient!

            beforeEach {
                status = 200
                header = "Train 805 is running late."
                entity = #"{"AgencyId":"CT","Trip":{"TripId":"CT:805"}}"#
                fakeSession = FakeScheduleHTTPClient()
                fakeSession.dataHandler = { url in
                    let json = """
                    [{"Id":"CT_1","Alert":{"ActivePeriod":[{"Start":1000,"End":2000}],"InformedEntity":[\(entity)],\
                    "HeaderText":{"Translation":[{"Text":"El tren","Language":"es"},{"Text":"\(header)","Language":"en"}]},\
                    "DescriptionText":{"Translation":[{"Text":"Expect delays. ","Language":"en"}]}}}]
                    """
                    let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
                    return (Data(json.utf8), response)
                }
            }

            context("with an alert for a train") {
                it("has the train number, the English header and the active period") {
                    let alerts = try await ServiceAlert.fetchFromNetwork(session: fakeSession)
                    let period = Date(timeIntervalSince1970: 1000)..<Date(timeIntervalSince1970: 2000)
                    expect(alerts).to(equal([
                        ServiceAlert(trainIds: [805], stopIds: [], text: "Train 805 is running late.", periods: [period])
                    ]))
                }
            }

            context("with an alert that has no header") {
                beforeEach { header = "" }

                it("uses the description") {
                    let alerts = try await ServiceAlert.fetchFromNetwork(session: fakeSession)
                    expect(alerts.first?.text).to(equal("Expect delays."))
                }
            }

            context("with an alert for a station") {
                beforeEach {
                    header = "Board on the southbound tracks."
                    entity = #"{"AgencyId":"CT"},{"AgencyId":"CT","StopId":"palo_alto"}"#
                }

                it("has the station id") {
                    let alerts = try await ServiceAlert.fetchFromNetwork(session: fakeSession)
                    expect(alerts.first?.stopIds).to(equal(["palo_alto"]))
                }
            }

            context("with a station notice that names a train") {
                beforeEach { entity = #"{"AgencyId":"CT","StopId":"palo_alto"}"# }

                it("leaves it out") {
                    let alerts = try await ServiceAlert.fetchFromNetwork(session: fakeSession)
                    expect(alerts).to(beEmpty())
                }
            }

            context("with a notice for most stations") {
                beforeEach {
                    header = "Arrive early."
                    entity = stationIds.values.map { #"{"AgencyId":"CT","StopId":"\#($0[0])"}"# }.joined(separator: ",")
                }

                it("leaves it out") {
                    let alerts = try await ServiceAlert.fetchFromNetwork(session: fakeSession)
                    expect(alerts).to(beEmpty())
                }
            }

            context("when the server responds with a non-2xx status") {
                beforeEach { status = 500 }

                it("throws with that status code") {
                    await expect { try await ServiceAlert.fetchFromNetwork(session: fakeSession) }
                        .to(throwError(ScheduleError.server(500)))
                }
            }
        }

        describe("ServiceAlert.text(_:trip:swapped:now:)") {
            let now = Date(timeIntervalSince1970: 1000)

            func alert(_ trainIds: [Int], _ text: String, from start: Double? = nil, to end: Double = 0) -> ServiceAlert {
                let periods = start.map { [Date(timeIntervalSince1970: $0)..<Date(timeIntervalSince1970: end)] }
                return ServiceAlert(trainIds: trainIds, stopIds: [], text: text, periods: periods ?? [])
            }
            func stationAlert(_ stopId: String, _ text: String) -> ServiceAlert {
                ServiceAlert(trainIds: [], stopIds: [stopId], text: text, periods: [])
            }
            func trip(_ trainIds: Int..., isFuture: Bool = false) -> Trip {
                let legs = trainIds.map { Leg(trainId: $0, station: "Palo Alto", depart: 480) }
                return Trip(id: trainIds[0], legs: legs, arrive: 540, isFuture: isFuture)
            }

            var alerts: [ServiceAlert] = []
            var selected: Trip?
            var swapped = false
            var text = ""

            beforeEach {
                alerts = [alert([503, 105], "503 runs ahead of 105"), alert([805], "805 is late")]
                selected = trip(503)
                swapped = false
            }

            justBeforeEach { text = ServiceAlert.text(alerts, trip: selected, swapped: swapped, now: now) }

            context("for a train with an alert") {
                it("is that alert") { expect(text).to(equal("503 runs ahead of 105")) }
            }

            context("for a train with no alert") {
                beforeEach { selected = trip(401) }

                it("is empty") { expect(text).to(beEmpty()) }
            }

            context("for a transfer with an alert for each train") {
                beforeEach { selected = trip(805, 503) }

                it("is both alerts") { expect(text).to(equal("503 runs ahead of 105 • 805 is late")) }
            }

            context("with an alert for the origin") {
                beforeEach { alerts = [stationAlert("palo_alto", "Board southbound")] }

                it("is that alert") { expect(text).to(equal("Board southbound")) }
            }

            context("with an alert for one of the origin's platforms") {
                beforeEach { alerts = [stationAlert("70171", "Board southbound")] }

                it("is that alert") { expect(text).to(equal("Board southbound")) }
            }

            context("with an alert for another station") {
                beforeEach { alerts = [stationAlert("san_mateo", "No elevator")] }

                it("is empty") { expect(text).to(beEmpty()) }
            }

            context("for tomorrow's train with the same number") {
                beforeEach { selected = trip(503, isFuture: true) }

                it("is empty") { expect(text).to(beEmpty()) }
            }

            context("for a train on a swapped schedule") {
                beforeEach { swapped = true }

                it("is empty") { expect(text).to(beEmpty()) }
            }

            context("with no train selected") {
                beforeEach { selected = nil }

                it("is empty") { expect(text).to(beEmpty()) }
            }

            context("during the active period") {
                beforeEach { alerts = [alert([503], "Late", from: 1000, to: 2000)] }

                it("is that alert") { expect(text).to(equal("Late")) }
            }

            context("after the active period") {
                beforeEach { alerts = [alert([503], "Late", from: 0, to: 1000)] }

                it("is empty") { expect(text).to(beEmpty()) }
            }

            context("before the active period") {
                beforeEach { alerts = [alert([503], "Late", from: 1001, to: 2000)] }

                it("is empty") { expect(text).to(beEmpty()) }
            }
        }
    }
}
