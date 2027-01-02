import Foundation

enum SeasonProjectLoader {
    static func load(from bundle: Bundle) -> (projects: [SeasonProject], warning: String?) {
        let result = CurriculumBundleLoader.decodeResourceResult(
            "season_projects",
            as: SeasonProjectDataset.self,
            in: bundle
        )
        let projects = (result.value?.projects ?? []).sorted {
            $0.unlockAfterChapterId < $1.unlockAfterChapterId
        }
        return (projects, result.warning)
    }
}
