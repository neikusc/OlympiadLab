# OlympiadLab

OlympiadLab is a native, offline-first macOS workspace for mathematical practice in grades 3–8. It uses SwiftUI, Swift Charts, and local SQLite storage.

## Screenshots

### Student dashboard

![Student dashboard showing practice options, recent tests, and progress](images/student-dashboard.png)

### Contest practice

![Contest practice showing a math question, a selected answer, and question navigation](images/contest-practice.png)

### Parent workspace

![Parent workspace showing a student profile and its test settings](images/parent-workspace.png)

## Build and run

Open `OlympiadLab.xcodeproj` in Xcode 26, choose the **OlympiadLab** scheme and **My Mac**, then build and run. The deployment target is macOS 15. Using the command line from the repository root:

```sh
xcodebuild -project OlympiadLab.xcodeproj -scheme OlympiadLab \
  -destination 'platform=macOS' -derivedDataPath DerivedData build
swift test --package-path Packages/OlympiadKit
```

Build the local Release app on Apple silicon with:

```sh
xcodebuild -project OlympiadLab.xcodeproj -scheme OlympiadLab \
  -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath DerivedData ARCHS=arm64 ONLY_ACTIVE_ARCH=YES build
```

In Finder, copy `DerivedData/Build/Products/Release/OlympiadLab.app` to Applications. The local build uses an ad hoc signature. Use the same approved production signing identity and bundle identifier `org.olympiadlab.mac` for publisher-distributed updates.

## Package the contest library

Building and running the **OlympiadLab** scheme in Xcode automatically includes the contest library from the repository’s `output` folder. The build loads Math Kangaroo's structured question JSON and figure images. For Beaver, it renders each independently indexed question as a single image to preserve diagrams and labels. Source PDFs remain in `output`. A source checkout without the local archive builds with an empty library.

The app target's build script discovers the archive at build time, so that target disables Xcode's user-script sandbox. The installed app continues to use the macOS App Sandbox.

Run `bash Scripts/package-local.sh` from the repository root to create `dist/OlympiadLab-AppleSilicon-Personal.zip`. Unzip it and copy the app to Applications. The packaged app opens the embedded questions without needing the original `output` folder. The Math Kangaroo copy is marked for purchaser’s use, so keep this build for personal use.

From the student dashboard select **Choose a Bundled Contest**, choose a contest, then select **Start Contest**. Work through one question at a time and change or clear selections until **Submit Contest**. The result counts correct answers out of the entire contest. A blank answer earns zero. The app retains prior results and saves in-progress choices by student.

Written-answer questions give immediate feedback after **Submit Answer**. Each problem allows three valid submissions and locks when solved. Integers, decimals, and fractions are accepted, and an invalid format uses no submission. To add a written question to a bundled `output/<series>/<year>/contest.json`, set its `type` to `numeric`, supply the accepted answers as strings in `accepted`, and omit `choices` or use an empty list. A JSON-only contest can be built without a source PDF.

Beaver is listed under **Computing** and uses the matching publisher solution booklets. Math Kangaroo is listed under **Mathematics**. Its key follows the US individual Grades 5–6 booklet. The published solution listing was cross-checked with the printed choices. For question 21, all 15 original bananas and pears must become apples, so all seven final bananas come from original apples, making E the correct option. [Math Kangaroo USA solution listing](https://mathkangaroo.oasis-lms.com/AssetListing/2025-Solutions-Grades-5-6-23082/2025Solutions56edAOG01082-32385)

These are untimed contest attempts. They record results separately from daily official tests and badges. The official question bank still requires review for manual imports. Parents can change contest subjects in **Contest Library**.

## Set up a student and add content

1. Set up parent access and retain the separate recovery code privately. To recover parent access, use that code and macOS authentication. A Mac login alone provides no parent access on a shared computer.
2. Create a student profile or let the student create their own profile. Leave the passphrase blank to allow anyone in the current Mac account to open that profile in one click. A parent can set, replace, or remove a child’s passphrase under **Students → Settings → Change Student Sign-in**. In the parent workspace assign the grade and test settings.
3. Open **Question Bank** → **Import Folder** and select a folder conforming to the [content contract](specs/001-olympiad-practice/contracts/test-content.md). Bundled originals are available under **Stage Sample** for grades 3–8.
4. Review and approve the exact problem and test revisions before the student can use them. The importer performs structural checks. A parent or authorized developer records mathematical approval.

For a fresh profile, go to **Students → Add Student**, enter the child's name and optional passphrase, then choose the grade under **Settings** and click **Save Settings**. Profiles can share a name. The short code next to the name distinguishes them on the sign-in screen. The new profile starts with empty history, and the previous profile keeps its records.

## Data and upgrades

The app stores its learning database and referenced content beneath its app container’s Application Support directory, in the `OlympiadLab` folder. For a sandboxed production install the usual path is `~/Library/Containers/org.olympiadlab.mac/Data/Library/Application Support/OlympiadLab`. Credentials are device-local Keychain items.

Use the parent **Data & Access** tab to export an encrypted backup to a new file in a location you choose. Save the password separately. Restore requires local parent access, the backup password, and confirmation. A verified copy of the previous data is retained through replacement. On a new installation, the parent must set a passphrase or explicitly allow one-click access for each restored profile. Sign-in choices are stored in the local Keychain.

Before updating, export a backup. Quit the old app and replace only its application bundle. Leave the app container in place. Version 1.0 establishes the first production format. Subsequent updates must verify preservation with a supported prior-release database and matching content. See the [release and validation guide](specs/001-olympiad-practice/quickstart.md).
