import Contacts

struct ContactsIntegrationTool: IntegrationTool {
    let name = "Contacts"
    private let store = CNContactStore()

    func canHandle(_ input: String) -> Bool {
        let keywords = ["contact", "phone", "email", "call", "person", "number"]
        let lower = input.lowercased()
        return keywords.contains { lower.contains($0) }
    }

    func execute(_ input: String) async throws -> String {
        let granted = try await requestAccess()
        guard granted else {
            return "Contacts access denied. Please enable it in Settings > Privacy > Contacts."
        }

        let lower = input.lowercased()

        // Count all contacts
        if lower.contains("how many") || lower.contains("count") || lower.contains("total") {
            return try countAllContacts()
        }

        // List all contacts
        if lower.contains("list all") || lower.contains("all contacts") || lower.contains("everyone") {
            return try listAllContacts()
        }

        // Search by phone number
        if let phoneNumber = extractPhoneNumber(from: input) {
            return try searchByPhone(phoneNumber)
        }

        // Search by email
        if lower.contains("email") && !lower.contains("find") && input.contains("@") {
            if let email = extractEmail(from: input) {
                return try searchByEmail(email)
            }
        }

        // Default: search by name
        let query = extractQuery(from: input)
        return try searchContacts(query: query)
    }

    private func requestAccess() async throws -> Bool {
        return try await store.requestAccess(for: .contacts)
    }

    // MARK: - Count

    private func countAllContacts() throws -> String {
        let keysToFetch: [CNKeyDescriptor] = [CNContactIdentifierKey as CNKeyDescriptor]
        let request = CNContactFetchRequest(keysToFetch: keysToFetch)
        var count = 0
        try store.enumerateContacts(with: request) { _, _ in
            count += 1
        }
        return "You have \(count) contact\(count == 1 ? "" : "s") in total."
    }

    // MARK: - List All

    private func listAllContacts() throws -> String {
        let keysToFetch: [CNKeyDescriptor] = [
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor
        ]
        let request = CNContactFetchRequest(keysToFetch: keysToFetch)
        request.sortOrder = .givenName

        var names: [String] = []
        try store.enumerateContacts(with: request) { contact, stop in
            let name = "\(contact.givenName) \(contact.familyName)".trimmingCharacters(in: .whitespaces)
            if !name.isEmpty {
                names.append(name)
            }
            if names.count >= 20 {
                stop.pointee = true
            }
        }

        if names.isEmpty {
            return "No contacts found."
        }

        let list = names.map { "- \($0)" }.joined(separator: "\n")
        return "Contacts (first \(names.count)):\n\(list)"
    }

    // MARK: - Search by Phone

    private func searchByPhone(_ phoneNumber: String) throws -> String {
        let keysToFetch: [CNKeyDescriptor] = [
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactPhoneNumbersKey as CNKeyDescriptor,
            CNContactEmailAddressesKey as CNKeyDescriptor
        ]

        let predicate = CNContact.predicateForContacts(matching: CNPhoneNumber(stringValue: phoneNumber))
        let contacts = try store.unifiedContacts(matching: predicate, keysToFetch: keysToFetch)

        if contacts.isEmpty {
            return "No contacts found with phone number '\(phoneNumber)'."
        }

        return formatContactDetails(contacts.first!)
    }

    // MARK: - Search by Email

    private func searchByEmail(_ email: String) throws -> String {
        let keysToFetch: [CNKeyDescriptor] = [
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactPhoneNumbersKey as CNKeyDescriptor,
            CNContactEmailAddressesKey as CNKeyDescriptor,
            CNContactPostalAddressesKey as CNKeyDescriptor
        ]

        // Search all contacts and filter by email
        let request = CNContactFetchRequest(keysToFetch: keysToFetch)
        var matches: [CNContact] = []
        try store.enumerateContacts(with: request) { contact, stop in
            for addr in contact.emailAddresses {
                if (addr.value as String).lowercased() == email.lowercased() {
                    matches.append(contact)
                    break
                }
            }
            if matches.count >= 5 { stop.pointee = true }
        }

        if matches.isEmpty {
            return "No contacts found with email '\(email)'."
        }

        return formatContactDetails(matches.first!)
    }

    // MARK: - Search by Name

    private func searchContacts(query: String) throws -> String {
        guard !query.isEmpty else {
            return "Please specify a name to search for."
        }

        let keysToFetch: [CNKeyDescriptor] = [
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactPhoneNumbersKey as CNKeyDescriptor,
            CNContactEmailAddressesKey as CNKeyDescriptor,
            CNContactPostalAddressesKey as CNKeyDescriptor
        ]

        let predicate = CNContact.predicateForContacts(matchingName: query)
        let contacts = try store.unifiedContacts(matching: predicate, keysToFetch: keysToFetch)

        if contacts.isEmpty {
            return "No contacts found matching '\(query)'."
        }

        if contacts.count == 1 {
            return formatContactDetails(contacts.first!)
        }

        let results = contacts.prefix(5).map { contact in
            var info = "\(contact.givenName) \(contact.familyName)"
            if let phone = contact.phoneNumbers.first {
                info += " - \(phone.value.stringValue)"
            }
            if let email = contact.emailAddresses.first {
                info += " - \(email.value as String)"
            }
            return "- \(info)"
        }.joined(separator: "\n")

        return "Found \(contacts.count) contact(s):\n\(results)"
    }

    // MARK: - Full Details

    private func formatContactDetails(_ contact: CNContact) -> String {
        var details = "Contact: \(contact.givenName) \(contact.familyName)"

        if !contact.phoneNumbers.isEmpty {
            details += "\nPhone numbers:"
            for phone in contact.phoneNumbers {
                let label = CNLabeledValue<CNPhoneNumber>.localizedString(forLabel: phone.label ?? "")
                details += "\n  - \(label): \(phone.value.stringValue)"
            }
        }

        if !contact.emailAddresses.isEmpty {
            details += "\nEmails:"
            for email in contact.emailAddresses {
                let label = CNLabeledValue<NSString>.localizedString(forLabel: email.label ?? "")
                details += "\n  - \(label): \(email.value as String)"
            }
        }

        if !contact.postalAddresses.isEmpty {
            details += "\nAddresses:"
            for addr in contact.postalAddresses {
                let a = addr.value
                let formatted = [a.street, a.city, a.state, a.postalCode, a.country as String]
                    .filter { !$0.isEmpty }
                    .joined(separator: ", ")
                details += "\n  - \(formatted)"
            }
        }

        return details
    }

    // MARK: - Extraction Helpers

    private func extractPhoneNumber(from input: String) -> String? {
        let pattern = "\\+?\\d[\\d\\s\\-()]{6,}"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
              let range = Range(match.range, in: input) else { return nil }
        let number = String(input[range]).replacingOccurrences(of: " ", with: "")
        return number
    }

    private func extractEmail(from input: String) -> String? {
        let pattern = "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
              let range = Range(match.range, in: input) else { return nil }
        return String(input[range])
    }

    private func extractQuery(from input: String) -> String {
        let stopWords = ["search", "find", "look", "up", "contact", "for", "the", "a", "an", "named", "called", "who", "is"]
        let words = input.lowercased().split(separator: " ").map(String.init)
        let filtered = words.filter { !stopWords.contains($0) }
        return filtered.joined(separator: " ")
    }
}
