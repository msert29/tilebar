import XCTest
@testable import TilebarCore

final class GitHubAndJiraTests: XCTestCase {

    func testGitHubPRDeduplicationPrioritizesReviewThenTaggedThenMine() {
        let prReview = GitHubPRItem(
            id: "acme/app#42", number: 42, title: "Fix auth", repoName: "acme/app",
            url: URL(string: "https://github.com/acme/app/pull/42"), bucket: .reviewRequested, isDraft: false
        )
        let prTaggedSame = GitHubPRItem(
            id: "acme/app#42", number: 42, title: "Fix auth", repoName: "acme/app",
            url: URL(string: "https://github.com/acme/app/pull/42"), bucket: .mentioned, isDraft: false
        )
        let prTaggedOther = GitHubPRItem(
            id: "acme/app#55", number: 55, title: "Update docs", repoName: "acme/app",
            url: URL(string: "https://github.com/acme/app/pull/55"), bucket: .mentioned, isDraft: false
        )
        let prMine = GitHubPRItem(
            id: "acme/app#60", number: 60, title: "Add Jira widget", repoName: "acme/app",
            url: URL(string: "https://github.com/acme/app/pull/60"), bucket: .authored, isDraft: true
        )

        let merged = GitHubAPIClient.deduplicatePRs(
            reviews: [prReview],
            tagged: [prTaggedSame, prTaggedOther],
            mine: [prMine]
        )

        XCTAssertEqual(merged.count, 3)
        XCTAssertEqual(merged[0].number, 42)
        XCTAssertEqual(merged[0].bucket, .reviewRequested)
        XCTAssertEqual(merged[1].number, 55)
        XCTAssertEqual(merged[1].bucket, .mentioned)
        XCTAssertEqual(merged[2].number, 60)
        XCTAssertEqual(merged[2].statusBadgeText, "Draft")
    }

    func testJiraActiveSprintPayloadParsingAndStatusTones() {
        let sampleJSON = """
        {
          "issues": [
            {
              "key": "ENG-412",
              "fields": {
                "summary": "Fix payment webhook retries",
                "status": {
                  "name": "In Progress",
                  "statusCategory": { "key": "indeterminate" }
                }
              }
            },
            {
              "key": "ENG-419",
              "fields": {
                "summary": "Add dark glass contrast",
                "status": {
                  "name": "To Do",
                  "statusCategory": { "key": "new" }
                }
              }
            },
            {
              "key": "ENG-398",
              "fields": {
                "summary": "Ship weather geolocation",
                "status": {
                  "name": "Done",
                  "statusCategory": { "key": "done" }
                }
              }
            }
          ]
        }
        """

        let tickets = JiraAPIClient.parseJiraSearchPayload(
            data: Data(sampleJSON.utf8),
            siteDomain: "acme.atlassian.net"
        )

        XCTAssertEqual(tickets.count, 3)
        XCTAssertEqual(tickets[0].key, "ENG-412")
        XCTAssertEqual(tickets[0].summary, "Fix payment webhook retries")
        XCTAssertEqual(tickets[0].statusName, "In Progress")
        XCTAssertEqual(tickets[0].statusTone, .inProgress)
        XCTAssertEqual(tickets[0].url?.absoluteString, "https://acme.atlassian.net/browse/ENG-412")

        XCTAssertEqual(tickets[1].statusTone, .todo)
        XCTAssertEqual(tickets[2].statusTone, .done)
    }

    func testJiraCredentialsNormalizesFullURLsToHost() {
        let fromFullURL = JiraCredentials(siteDomain: "https://Acme.Atlassian.net/jira/your-work?tab=recent", email: " dev@acme.com ")
        XCTAssertEqual(fromFullURL.siteDomain, "acme.atlassian.net")
        XCTAssertEqual(fromFullURL.email, "dev@acme.com")

        let fromBareHost = JiraCredentials(siteDomain: "myteam.atlassian.net/", email: "dev@myteam.com")
        XCTAssertEqual(fromBareHost.siteDomain, "myteam.atlassian.net")
    }

    func testJiraParserFallsBackToIDWhenKeyOmitted() {
        let sparseJSON = """
        {
          "issues": [
            {
              "id": "10455",
              "fields": {
                "summary": "Review onboarding copy",
                "status": { "name": "In Review", "statusCategory": { "key": "indeterminate" } }
              }
            }
          ]
        }
        """
        let tickets = JiraAPIClient.parseJiraSearchPayload(
            data: Data(sparseJSON.utf8),
            siteDomain: "acme.atlassian.net"
        )
        XCTAssertEqual(tickets.count, 1)
        XCTAssertEqual(tickets[0].key, "#10455")
        XCTAssertEqual(tickets[0].summary, "Review onboarding copy")
        XCTAssertEqual(tickets[0].statusName, "In Review")
        XCTAssertEqual(tickets[0].statusTone, .inProgress)
    }

    func testJiraParserHandlesMCPNodesAndFlatShapes() {
        let nodesJSON = """
        {
          "issues": {
            "nodes": [
              {
                "key": "ENG-101",
                "summary": "Ship Jira OAuth MCP",
                "status": { "name": "In Progress", "statusCategory": { "key": "indeterminate" } }
              }
            ]
          }
        }
        """
        let tickets = JiraAPIClient.parseJiraSearchPayload(
            data: Data(nodesJSON.utf8),
            siteDomain: "acme.atlassian.net"
        )
        XCTAssertEqual(tickets.count, 1)
        XCTAssertEqual(tickets[0].key, "ENG-101")
        XCTAssertEqual(tickets[0].summary, "Ship Jira OAuth MCP")
        XCTAssertEqual(tickets[0].statusName, "In Progress")
        XCTAssertEqual(tickets[0].statusTone, .inProgress)
    }
}
