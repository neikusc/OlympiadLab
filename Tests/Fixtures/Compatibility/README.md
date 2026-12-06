# Compatibility baseline

OlympiadLab 1.0 establishes schema 1 and bundle identifier `org.olympiadlab.mac`. There is no prior production build, database, or signing identity. Store migration tests exercise synthetic schema 0 data.

`olympiadlab-1.0-synthetic.sqlite3` captures the schema 1 SQLite format from `approvedTestSurvivesRecoveryAndEncryptedRestore`. It contains two synthetic same-name profiles, differing settings, a finalized test and review rating, a paused test, and the approved original [grade 5 content](../Content/SampleContent/grade-5), including its local image assets. It contains no device credentials. The package suite reads this captured database and checks records and referenced assets.

Use the fixture for format regression. For release qualification, use an isolated account with the production-signed app and capture the resulting store and matching content. Future releases must rehearse replacement of each supported prior signed version and compare durable records and historical assets. Preserve the production bundle and signing identity across updates.
