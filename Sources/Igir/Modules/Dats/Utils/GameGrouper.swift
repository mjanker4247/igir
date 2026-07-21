import Foundation

public enum GameGrouper {
    public static func getMultiTrackDiscCommonName(_ romName: String) -> String {
        romName
            .replacingOccurrences(of: #" ?\(Track [0-9]+\)"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(
                of: #" ?\(Track [0-9]+ of [0-9]+\)"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
    }

    public static func getMultiDiscCommonName(_ gameName: String) -> String {
        getMultiTrackDiscCommonName(gameName)
            .replacingOccurrences(of: #" ?\(Dis[ck] [0-9]+\)"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(
                of: #" ?\(Dis[ck] [0-9]+ of [0-9]+\)"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
    }

    public static func groupMultiDiscGames<T>(
        _ values: [T],
        gameNameMapper: (T) -> String
    ) -> [String: [T]] {
        values.reduce(into: [String: [T]]()) { map, value in
            let stripped = getMultiDiscCommonName(gameNameMapper(value))
            map[stripped, default: []].append(value)
        }
    }
}
