extension SessionRecord {
    /// acpx's `sessionHasAgentMessages`: whether the conversation holds any agent reply.
    public var hasAgentMessages: Bool {
        messages.contains { if case .agent = $0 { return true } else { return false } }
    }
}
