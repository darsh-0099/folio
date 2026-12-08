import Foundation

/// The current HTTP transfer is authoritative for byte length. OPDS length hints
/// may describe an older archive revision, including a regenerated PG mirror.
enum TransferIntegrity {
    static func check(bytes: Int64, declaredLength: Int64, contentEncoding: String?) throws {
        guard bytes > 0 else { throw FolioError.message("The download is empty. Please retry.") }
        let encoding = (contentEncoding ?? "identity").lowercased().trimmingCharacters(in: .whitespaces)
        if declaredLength > 0, encoding == "identity", bytes != declaredLength {
            throw FolioError.message("The transfer is incomplete. Please retry.")
        }
        // URLSession may decode HTTP content-encoding. Its compressed length must
        // not be compared with decoded bytes; format and checksum checks still run.
    }
}
