import Foundation
import Quick
import Nimble
@testable import NextCaltrain

final class AlertFeedSpec: AsyncSpec {
    override class func spec() {
        describe("AlertFeed") {
            let opened = Date(timeIntervalSince1970: 0)
            let json = """
            [{"Alert":{"InformedEntity":[{"Trip":{"TripId":"CT:805"}}],\
            "HeaderText":{"Translation":[{"Text":"Late","Language":"en"}]}}}]
            """

            var status = 200
            var fetches = 0
            var feed: AlertFeed!

            beforeEach {
                status = 200
                fetches = 0
                let fakeSession = FakeScheduleHTTPClient()
                fakeSession.dataHandler = { url in
                    fetches += 1
                    let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
                    return (Data(json.utf8), response)
                }
                feed = await AlertFeed(session: fakeSession)
                await feed.refreshIfDue(now: opened)
            }

            context("when the app opens") {
                it("fetches once") { expect(fetches).to(equal(1)) }

                it("has the alerts") {
                    let texts = await feed.alerts.map(\.text)
                    expect(texts).to(equal(["Late"]))
                }
            }

            context("just before 2 minutes") {
                beforeEach { await feed.refreshIfDue(now: opened.addingTimeInterval(119)) }

                it("has not fetched again") { expect(fetches).to(equal(1)) }
            }

            context("after 2 minutes") {
                beforeEach { await feed.refreshIfDue(now: opened.addingTimeInterval(120)) }

                it("fetches again") { expect(fetches).to(equal(2)) }
            }

            context("when the next fetch fails") {
                beforeEach {
                    status = 500
                    await feed.refreshIfDue(now: opened.addingTimeInterval(120))
                }

                it("has no alerts") {
                    let alerts = await feed.alerts
                    expect(alerts).to(beEmpty())
                }
            }
        }
    }
}
