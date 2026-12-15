import Foundation
import ReaderCore

let runner = CheckRunner()
PageRangeChecks.run(runner)
ValidatorChecks.run(runner)
LinkPolicyChecks.run(runner)
NavigationChecks.run(runner)
StoreChecks.run(runner)
FormatChecks.run(runner)
WordPictureChecks.run(runner)
await QuestionChecks.run(runner)
await UsageChecks.run(runner)
exit(runner.report())
