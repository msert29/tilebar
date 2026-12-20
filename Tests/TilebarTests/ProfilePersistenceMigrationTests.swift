import XCTest
@testable import TilebarCore

final class ProfilePersistenceMigrationTests: XCTestCase {
    private var tempDir: URL!
    private var store: ProfileStore!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("TilebarTests-\(UUID().uuidString)", isDirectory: true)
        store = try ProfileStore(baseDirectory: tempDir)
    }

    override func tearDownWithError() throws {
        store = nil
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testAtomicWorkspaceRoundTripAndFloatingPerDisplay() throws {
        var ws = ProfileStore.defaultStarterWorkspace()
        ws.floatingPositionsByDisplay["display-1"] = SavedPoint(x: 320, y: 420)
        ws.floatingPositionsByDisplay["display-2"] = SavedPoint(x: 1820, y: 200)
        try store.saveWorkspace(ws)

        let reloaded = store.loadWorkspace()
        XCTAssertEqual(reloaded.schemaVersion, TilebarWorkspaceData.currentSchemaVersion)
        XCTAssertEqual(reloaded.profiles.count, ws.profiles.count)
        XCTAssertEqual(reloaded.floatingPositionsByDisplay["display-1"], SavedPoint(x: 320, y: 420))
        XCTAssertEqual(reloaded.floatingPositionsByDisplay["display-2"], SavedPoint(x: 1820, y: 200))
    }

    func testSchemaV1MigratesCleanlyToV2() throws {
        let daily = ProfileStore.starterDailyProfile()
        let v1 = TilebarWorkspaceDataV1(
            schemaVersion: 1,
            activeProfileID: daily.id,
            profiles: [daily],
            floatingOriginX: 250,
            floatingOriginY: 310
        )
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let raw = try enc.encode(v1)
        try raw.write(to: store.workspaceFileURL, options: .atomic)

        let migrated = store.loadWorkspace()
        XCTAssertEqual(migrated.schemaVersion, 2)
        XCTAssertEqual(migrated.activeProfileID, daily.id)
        XCTAssertEqual(migrated.floatingPositionsByDisplay["main"], SavedPoint(x: 250, y: 310))
    }

    func testProfileImportExportMintsNewID() throws {
        let founder = ProfileStore.starterFounderProfile()
        let exported = try store.exportProfileJSON(founder)
        let imported = try store.importProfileJSON(exported)
        XCTAssertEqual(imported.name, founder.name)
        XCTAssertEqual(imported.widgets.count, founder.widgets.count)
        XCTAssertNotEqual(imported.id, founder.id)
    }
}
