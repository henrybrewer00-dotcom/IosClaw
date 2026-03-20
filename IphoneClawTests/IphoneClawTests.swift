import Testing
@testable import IphoneClaw

struct IphoneClawTests {
    @Test func engineInitializes() async throws {
        let engine = ClawEngine()
        #expect(engine.messages.isEmpty)
        #expect(engine.isProcessing == false)
    }

    @Test func calendarToolCanHandle() async throws {
        let tool = CalendarIntegrationTool()
        #expect(tool.canHandle("show my calendar"))
        #expect(!tool.canHandle("hello world"))
    }

    @Test func contactsToolCanHandle() async throws {
        let tool = ContactsIntegrationTool()
        #expect(tool.canHandle("find contact John"))
        #expect(!tool.canHandle("what time is it"))
    }

    @Test func remindersToolCanHandle() async throws {
        let tool = RemindersIntegrationTool()
        #expect(tool.canHandle("add a reminder"))
        #expect(!tool.canHandle("open settings"))
    }
}
