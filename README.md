# OlympiadLab

OlympiadLab is a native, offline-first macOS workspace for mathematical practice in grades 3–8. It uses SwiftUI, Swift Charts, and local SQLite storage.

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

Building and running the **OlympiadLab** scheme in Xcode automatically includes the contest library from the repository’s `output` folder. The build discovers `problems.pdf` files and includes matching `solutions.pdf` files when available. A source checkout without the local archive builds with an empty library. Original PDF pages contain their figures and source credits.

The app target's build script discovers the archive at build time, so that target disables Xcode's user-script sandbox. The installed app continues to use the macOS App Sandbox.

Run `bash Scripts/package-local.sh` from the repository root to create `dist/OlympiadLab-AppleSilicon-Personal.zip`. Unzip it and copy the app to Applications. The packaged app opens the embedded booklets without needing the original `output` folder. The Math Kangaroo copy is marked for purchaser’s use, so keep this build for personal use.

From the student dashboard select **Choose a Bundled Contest**, choose a booklet, then select **Start Contest**. The packaged contents are ready to use immediately without parent review. The app saves an answer sheet per student. Beaver Computing Challenge is listed under **Computing** and scored using the matching publisher solution booklet. Math Kangaroo is listed under **Mathematics** and saves submitted answers without a score because the purchaser copy has no key. These are untimed contest attempts and do not use official daily test quotas or award official badges. The separate official question bank still requires review for manual imports. Parents can change contest subjects in **Contest Library**.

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
