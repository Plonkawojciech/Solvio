import SwiftUI

// MARK: - Model

/// Prognoza z CRM-a (`/api/crm/bank/insights`). Wszystko policzył serwer —
/// to te same kwoty, które widać na webie w Banku → Terminy. Apka niczego
/// nie przelicza i nie dopowiada: brak kwoty zostaje brakiem.
struct BankInsights: Decodable, Equatable {
    let scope: String
    let days: Int
    let groups: [InsightGroup]
    let series: [InsightSeries]
}

struct InsightGroup: Decodable, Equatable, Identifiable {
    let key: String
    let label: String
    let accounts: Int
    let totals: [InsightTotals]
    let items: [InsightItem]
    let issues: [InsightIssue]
    var id: String { key }
}

struct InsightTotals: Decodable, Equatable, Identifiable {
    let currency: String
    let balance: Double?
    let incoming: Double
    let outgoing: Double
    let unknownAmounts: Int
    let balanceAfter: Double?
    var id: String { currency }
}

struct InsightIssue: Decodable, Equatable, Identifiable {
    let code: String
    let text: String
    var id: String { code + text }
}

struct InsightItem: Decodable, Equatable, Identifiable {
    let id: String
    let source: String
    let direction: String
    let date: String
    let windowDays: Int
    let amount: Double?
    let amountMin: Double?
    let amountMax: Double?
    let currency: String
    let title: String
    let detail: String
    let certainty: String
    let status: String
    let webPath: String
}

struct InsightSeries: Decodable, Equatable, Identifiable {
    let key: String
    let title: String
    let direction: String
    let currency: String
    let cadenceLabel: String
    let expectedAmount: Double
    let fixedAmount: Bool
    let nextDate: String?
    let windowDays: Int
    let confidence: String
    let state: String
    let decision: String?
    let occurrences: Int
    var id: String { key }
}

enum BankInsightsRepo {
    static func load(scope: String) async throws -> BankInsights {
        try await ApiClient.shared.get("/api/crm/bank/insights", query: [URLQueryItem(name: "scope", value: scope)])
    }
}

// MARK: - Ekran

/// Najbliższe 30 dni na podmiot i stałe płatności z wyciągu. Potwierdzanie
/// serii i zapłat jest na webie: wiersz otwiera właściwy ekran w Solvio.
struct BankInsightsView: View {
    let scope: String

    @EnvironmentObject private var locale: AppLocale
    @EnvironmentObject private var router: AppRouter
    @State private var insights: BankInsights?
    @State private var unavailable = false
    @State private var failed = false
    @State private var loading = false

    var body: some View {
        ZStack {
            PaperBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    if failed { StaleNotice { Task { await load() } } }
                    if let insights {
                        ForEach(insights.groups) { group in groupCard(group, days: insights.days) }
                        seriesCard(insights.series.filter { $0.state == "ACTIVE" && $0.decision != "REJECTED" })
                    } else if unavailable {
                        EmptyStateView(icon: "calendar.badge.exclamationmark", title: locale.t("insights.unavailable"))
                    } else if loading || !failed {
                        ForEach(0..<3, id: \.self) { _ in SkeletonBlock(height: 120) }
                    }
                }
                .padding(Theme.Spacing.md)
                .padding(.bottom, 96)
            }
            .refreshable { await load() }
        }
        .navigationTitle(locale.t(scope == "PRYWATNE" ? "insights.titlePrivate" : "insights.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            insights = try await BankInsightsRepo.load(scope: scope)
            failed = false
            unavailable = false
        } catch ApiError.notFound {
            insights = nil
            unavailable = true
        } catch {
            // Poprzednia prognoza zostaje na ekranie, ale z banerem: nie udajemy świeżych danych.
            failed = true
        }
    }

    private func open(_ path: String) {
        guard let page = WebPage(path: path) else { return }
        Haptics.selection()
        router.web = page
    }

    private func groupCard(_ group: InsightGroup, days: Int) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(group.label)
                .font(AppFont.bodyMedium)
                .foregroundColor(Theme.foreground)
            ForEach(group.totals) { t in totalsRow(t, days: days) }
            ForEach(group.issues) { issue in
                Text(issue.text)
                    .font(AppFont.caption)
                    .foregroundColor(issue.code == "CONSENT" || issue.code == "STALE" ? Theme.warning : Theme.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if group.items.isEmpty {
                Text(locale.t("insights.nothing"))
                    .font(AppFont.caption)
                    .foregroundColor(Theme.mutedForeground)
            } else {
                RowsCard(items: group.items) { item in
                    Button { open(item.webPath) } label: { itemRow(item) }
                        .buttonStyle(.plain)
                        .accessibilityHint(locale.t("company.openInSolvio"))
                }
            }
        }
    }

    private func totalsRow(_ t: InsightTotals, days: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            DetailLine(label: locale.t("insights.balance"), value: t.balance.map { Fmt.amount($0, currency: t.currency) } ?? locale.t("insights.unknown"))
            DetailLine(label: locale.t("insights.incoming"), value: "+" + Fmt.amount(t.incoming, currency: t.currency), valueColor: Theme.success)
            DetailLine(label: locale.t("insights.outgoing"), value: "−" + Fmt.amount(t.outgoing, currency: t.currency))
            if t.unknownAmounts > 0 {
                Text(locale.pluralized("insights.unknownAmounts", count: t.unknownAmounts))
                    .font(AppFont.caption)
                    .foregroundColor(Theme.warning)
            }
            DetailLine(
                label: String(format: locale.t("insights.after"), days),
                value: t.balanceAfter.map { Fmt.amount($0, currency: t.currency) } ?? locale.t("insights.unknown"),
                emphasized: true
            )
        }
        .padding(Theme.Spacing.md)
        .paperCard(shadow: 0)
    }

    private func itemRow(_ item: InsightItem) -> some View {
        let value: String = {
            guard let amount = item.amount else { return locale.t("insights.noAmount") }
            let sign = item.direction == "IN" ? "+" : "−"
            return (item.amountMin != nil ? "~" : "") + sign + Fmt.amount(amount, currency: item.currency)
        }()
        let note: String = {
            switch item.status {
            case "OVERDUE": return locale.t("insights.overdue")
            case "LOOKS_PAID": return locale.t("insights.looksPaid")
            case "DUPLICATE": return locale.t("insights.duplicate")
            default:
                if item.source == "SERIES" { return locale.t(item.certainty == "EXPECTED" ? "insights.expected" : "insights.uncertain") }
                return locale.t("insights.source." + item.source)
            }
        }()
        let lead = Fmt.dayMonth(item.date) + (item.windowDays > 0 ? " ±\(item.windowDays)" : "")
        return CompanyRow(
            lead: lead,
            leadColor: item.status == "OVERDUE" ? Theme.destructive : Theme.mutedForeground,
            title: item.title,
            subtitle: item.detail,
            value: value,
            valueColor: item.status == "LOOKS_PAID" || item.status == "DUPLICATE" ? Theme.mutedForeground : (item.direction == "IN" ? Theme.success : Theme.foreground),
            note: note,
            noteColor: item.status == "OVERDUE" ? Theme.destructive : (item.status == "LOOKS_PAID" || item.status == "DUPLICATE" ? Theme.warning : Theme.mutedForeground)
        )
    }

    @ViewBuilder
    private func seriesCard(_ series: [InsightSeries]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(locale.t("insights.series"))
                .font(AppFont.bodyMedium)
                .foregroundColor(Theme.foreground)
            if series.isEmpty {
                Text(locale.t("insights.noSeries"))
                    .font(AppFont.caption)
                    .foregroundColor(Theme.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                RowsCard(items: series) { s in
                    Button { open("/finanse/bank?widok=stale") } label: {
                        CompanyRow(
                            lead: s.nextDate.map { Fmt.dayMonth($0) },
                            title: s.title,
                            subtitle: "\(s.cadenceLabel), \(locale.pluralized("insights.payments", count: s.occurrences))",
                            value: (s.fixedAmount ? "" : "~") + (s.direction == "IN" ? "+" : "−") + Fmt.amount(s.expectedAmount, currency: s.currency),
                            note: locale.t(s.decision == "CONFIRMED" ? "insights.confirmed" : "insights.confidence." + s.confidence)
                        )
                    }
                    .buttonStyle(.plain)
                }
                Text(locale.t("insights.decideOnWeb"))
                    .font(AppFont.caption)
                    .foregroundColor(Theme.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Panel: prywatne najbliższe 30 dni

/// Wejście z Panelu do prywatnej prognozy. Klucz CRM bez prywatnych rachunków
/// dostaje 404 — wtedy karty nie ma, zamiast pustej prognozy „nic do zapłaty".
struct PrivateInsightsLink: View {
    @EnvironmentObject private var locale: AppLocale
    @EnvironmentObject private var router: AppRouter
    @State private var totals: InsightTotals?
    @State private var available = false

    var body: some View {
        Group {
            if available {
                Button {
                    Haptics.selection()
                    router.push(.bankInsights(scope: "PRYWATNE"))
                } label: {
                    HStack(spacing: Theme.Spacing.sm) {
                        Image(systemName: "calendar.badge.clock")
                            .foregroundColor(Theme.mutedForeground)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(locale.t("insights.titlePrivate"))
                                .font(AppFont.bodyMedium)
                                .foregroundColor(Theme.foreground)
                            if let totals {
                                Text(locale.t("insights.outgoing") + ": " + Fmt.amount(totals.outgoing, currency: totals.currency))
                                    .font(AppFont.caption)
                                    .foregroundColor(Theme.mutedForeground)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote)
                            .foregroundColor(Theme.mutedForeground)
                    }
                    .padding(Theme.Spacing.md)
                    .paperCard(shadow: 0)
                }
                .buttonStyle(.plain)
            }
        }
        .task {
            guard let insights = try? await BankInsightsRepo.load(scope: "PRYWATNE") else { return }
            available = true
            totals = insights.groups.first?.totals.first { $0.currency == "PLN" }
        }
    }
}
