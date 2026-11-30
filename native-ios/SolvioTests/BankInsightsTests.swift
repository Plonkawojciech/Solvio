import XCTest
@testable import Solvio

/// Kształt odpowiedzi `GET /api/v1/bank/insights` z CRM-a (przez most Solvio).
final class BankInsightsTests: XCTestCase {
    private let json = """
    {"scope":"FIRMA","generatedAt":"2026-11-30T09:00:00.000Z","from":"2026-11-30","to":"2026-12-30","days":30,
     "groups":[{"key":"entity:e1","label":"JDG Wojtek","entityId":"e1","entityKey":"wojtek","accounts":1,
       "totals":[{"currency":"PLN","balance":null,"balanceAt":null,"incoming":0,"outgoing":55.35,"unknownAmounts":1,"balanceAfter":null}],
       "items":[{"id":"obligation:o2","source":"OBLIGATION","direction":"OUT","date":"2026-12-28","windowDays":0,"amount":null,"amountMin":null,"amountMax":null,"currency":"PLN","title":"JPK_V7 2026-11","detail":"Okres 2026-11, kwota nieznana","certainty":"UNCERTAIN","status":"OPEN","webPath":"/ksiegowosc/wojtek?tab=pulpit&okres=2026-11"},
                {"id":"series:k:2026-12-12","source":"SERIES","direction":"OUT","date":"2026-12-12","windowDays":2,"amount":55.35,"amountMin":null,"amountMax":null,"currency":"PLN","title":"Google Ireland","detail":"co miesiąc","certainty":"EXPECTED","status":"OPEN","webPath":"/finanse/bank?widok=stale"}],
       "issues":[{"code":"STALE","text":"Ostatnie pobranie jest starsze niż 36 h."}]}],
     "series":[{"key":"a1|OUT|PLN|name:GOOGLE IRELAND","accountId":"a1","accountName":"PKO","scope":"FIRMA","entityId":"e1","direction":"OUT","currency":"PLN","title":"Google Ireland","cadence":"MONTHLY","cadenceLabel":"co miesiąc","expectedAmount":55.35,"amountMin":55.35,"amountMax":55.35,"fixedAmount":true,"lastDate":"2026-11-12","nextDate":"2026-12-12","windowDays":2,"confidence":"HIGH","state":"ACTIVE","decision":null,"occurrences":6,"refunds":[],"evidence":[],"coveredBy":null,"reasons":[]}],
     "ownTransfers":{"count":0,"out":{},"in":{}}}
    """

    func testDecodesServerShapeWithoutInventingAmounts() throws {
        let insights = try JSONDecoder().decode(BankInsights.self, from: Data(json.utf8))
        let group = try XCTUnwrap(insights.groups.first)
        XCTAssertEqual(group.label, "JDG Wojtek")
        XCTAssertNil(group.totals.first?.balance, "brak salda zostaje brakiem, nie zerem")
        XCTAssertNil(group.items.first?.amount)
        XCTAssertEqual(group.items.last?.windowDays, 2)
        XCTAssertEqual(insights.series.first?.decision, nil)
        XCTAssertEqual(insights.series.first?.nextDate, "2026-12-12")
    }
}
