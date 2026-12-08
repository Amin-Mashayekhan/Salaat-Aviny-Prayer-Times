# Code signing policy

**Status:** applied for free code signing through the SignPath Foundation open-source programme.
Until the application is accepted, the Windows files are not signed, and Windows shows "Windows
protected your PC" when the installer is opened. Releases up to and including 1.1.0 are unsigned.

Once the project is accepted, Windows releases are signed as follows:

> Free code signing provided by [SignPath.io](https://about.signpath.io/), certificate by
> [SignPath Foundation](https://signpath.org/)

Certificates of this programme name SignPath Foundation as the publisher, so Windows shows
"SignPath Foundation" as the publisher of the signed files.

## Team roles

The project has one maintainer, who holds every role:

| Role | Members |
|---|---|
| Committers and reviewers | [Amin-Mashayekhan](https://github.com/Amin-Mashayekhan) |
| Approvers | [Amin-Mashayekhan](https://github.com/Amin-Mashayekhan) |

- **Committers** may change the source without further review.
- **Reviewers** review every change from anyone else (pull requests) before it is merged.
- **Approvers** approve each signing request by hand in SignPath before anything is signed.

Everyone in these roles uses multi-factor authentication for GitHub and for SignPath.

## What is signed

Only files built from this repository are signed:

| Release file | Signed |
|---|---|
| `Salaat-Windows-x64-Installer.exe` | the installer itself, and `salaat.exe`, the program it installs |
| `Salaat-Windows-x64-Portable.zip` | `salaat.exe` inside the archive |

Files that come from other projects are not signed with this certificate: the Flutter engine
(`flutter_windows.dll`), the plugin libraries in the program folder and the Microsoft Visual C++
runtime libraries (these keep Microsoft's own signature). The Android, Linux and macOS files are not
signed through SignPath; the Android app is signed with the project's own key.

## How a release is signed

1. A release starts from a version tag. GitHub Actions builds it from that tag on GitHub-hosted runners
   ([release workflow](.github/workflows/release.yml)); nothing is built or signed on a personal
   computer.
2. The workflow uploads the unsigned `salaat.exe` and sends it to SignPath. SignPath checks that the
   file came from this repository's workflow, and the approver approves the request. The installer
   and the portable zip are then built from the signed program, and the installer is sent and approved
   the same way.
3. The artifact configurations in [.signpath/artifact-configurations](.signpath/artifact-configurations)
   are kept identical to those in SignPath. They name the exact files to sign and require the product
   name `Salaat` and the release version (for example `1.1.0+3`, the `version:` of `app/pubspec.yaml`)
   as the product version of every signed file.

## Privacy

This program will not transfer any information to other networked systems unless specifically
requested by the user or the person installing or operating it.

It works offline. It uses the internet only for these features, each started by the user:

| Feature | When | Sent to |
|---|---|---|
| Place search | the user types a place name and presses Search | OpenStreetMap Nominatim ([privacy policy](https://osmfoundation.org/wiki/Privacy_Policy), [usage policy](https://operations.osmfoundation.org/policies/nominatim/)) |
| Details of a found place | the user picks a search result | Open-Meteo ([terms and privacy](https://open-meteo.com/en/terms)) |
| Street map of the qibla page | the user switches the map on | OpenStreetMap tile servers ([privacy policy](https://osmfoundation.org/wiki/Privacy_Policy), [tile usage policy](https://operations.osmfoundation.org/policies/tiles/)) |
| Satellite map of the qibla page | the user chooses the satellite style | Esri World Imagery ([privacy](https://www.esri.com/en-us/privacy/overview)) |
| Clock check | the user turns it on in Settings (off by default) | the time server the user sets, `pool.ntp.org` by default ([NTP Pool Project](https://www.ntppool.org/)) |
| Find my position (qibla page) | the user presses the button | asked from the Windows location service; the app keeps the position in memory only, never stores it and sends it nowhere (with the map on, the map pictures of that area are loaded as above) |

There is no account, no advertising and no tracking. The installer changes nothing on the system
beyond installing the program for the current user; starting with Windows is an option the user
chooses. The program can be removed in Windows Settings > Apps, and the uninstaller asks whether to
keep the user's settings.
