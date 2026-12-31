# How do I build a .NET MAUI or Uno iOS app from Windows without owning a Mac?

Use GitHub Actions' free standard macOS runners (`xcode-27`) to compile your iOS app, boot an iPhone simulator, save a screenshot, and verify an unsigned Release device build on every push without an Apple account. Visual Studio 2026 removed [iOS Hot Restart](https://learn.microsoft.com/en-us/dotnet/maui/ios/hot-restart?view=net-maui-10.0) and Visual Studio for Mac was retired on August 31, 2024, so every Windows .NET MAUI and Uno Platform iOS build now runs on a Mac with Xcode.

<img src="docs/simulator.png" width="230" alt="This template's .NET MAUI app in the iPhone simulator, captured by GitHub Actions">

That's this repository's app on December 29, 2026, from [its first green run](https://github.com/Meridian-15/maui-ios-without-mac/actions/runs/52634762200).

We're [Roomier](https://roomier.dev), and we rent out Macs. `npx -y roomier up` doesn't support .NET MAUI or Uno, so on a rented Mac mini M6 you install .NET into `$HOME/.dotnet` over SSH (`npx -y roomier ssh`), build with `dotnet`, and open the Mac's desktop in your browser to use the iPhone simulator. It's US$139 a month, US$59 a week, or [US$15 a day](https://roomier.dev/mac/order?for=day&from=github). A day or week ends on its own, and you can cancel a month any day and [only pay for the days you had it](https://roomier.dev/mac/order?for=month&from=github).

## Add this to an existing .NET MAUI or Uno app (Windows or Linux)

1. **Copy the workflow and scripts** from this repository into yours:

```text
.github/workflows/ios.yml
ci/xcode.sh
ci/install-dotnet.sh
ci/simulator.sh
ci/build-unsigned.sh
```

Stage the scripts as executable (works on Windows Git Bash, PowerShell, Linux, and macOS):

```sh
git add --chmod=+x ci/*.sh
```

2. **Point `PROJECT_PATH` and `TARGET_FRAMEWORK` at your project** in `.github/workflows/ios.yml`. For an Uno Platform or plain `.NET for iOS` project, pass `ios` instead of `maui` to `ci/install-dotnet.sh`.
3. **Adopt the Xcode 27 `UIScene` lifecycle.** Apple requires iOS apps built with Xcode 27 to use `UIScene`, or they crash at launch ([dotnet/macios#26837](https://github.com/dotnet/macios/issues/26837)). Add `Platforms/iOS/SceneDelegate.cs` (`[Register("SceneDelegate")] public class SceneDelegate : MauiUISceneDelegate { }`) and the `UIApplicationSceneManifest` block in `Platforms/iOS/Info.plist`, as shown in `TinyMaui/`.
4. **Push to `main`.** Open the **Actions** tab, wait for the `simulator` and `unsigned` jobs to finish, and download `ios-simulator-screenshot` (`simulator.png`) and `ios-unsigned-app`.

Starting from scratch instead? Click **Use this template**, push to `main`, and download both artifacts from **Actions**.

## Building on a remote Mac over SSH without `sudo`

If you have SSH access to a Mac running Xcode 27.3 with a standard user account, keep editing in Visual Studio or VS Code on Windows and run the iOS build directly on the Mac:

1. **Install .NET and the workload into `$HOME/.dotnet` (no `sudo`):**

```sh
curl -sSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
bash /tmp/dotnet-install.sh --version 11.0.101 --install-dir "$HOME/.dotnet"
export DOTNET_ROOT="$HOME/.dotnet"
export PATH="$HOME/.dotnet:$HOME/.dotnet/tools:$PATH"
dotnet workload install maui --version 11.0.101.2
```

On December 30, 2026, we ran this on our Mac mini M6 over SSH from another Mac: 50 seconds for .NET and the workload, 14 for the first simulator build of `TinyMaui`, 18 to start the simulator and open the app, and 23 for the unsigned Release build for an iPhone.

Add the two `export` lines to `~/.zshrc` on the Mac. For `.NET 10` LTS, use `10.0.405` and `10.0.405.2`. For Uno Platform or plain `.NET for iOS`, replace `maui` with `ios`.

2. **Copy your project over SSH or pull from Git**, then build or launch in the Simulator ([Microsoft iOS CLI docs](https://github.com/dotnet/docs-maui/blob/main/docs/ios/cli.md)):

```sh
dotnet build TinyMaui/TinyMaui.csproj -f net11.0-ios -c Debug -r iossimulator-arm64
dotnet build -t:Run -f net11.0-ios
```

3. **Publish a signed `.ipa` for TestFlight or the App Store** (requires an [Apple Developer Program](https://developer.apple.com/programs/) membership, US$99/year; [Microsoft publish CLI docs](https://github.com/dotnet/docs-maui/blob/main/docs/ios/deployment/publish-cli.md)):

```sh
dotnet publish TinyMaui/TinyMaui.csproj -f net11.0-ios -c Release -r ios-arm64 \
  -p:ArchiveOnBuild=true \
  -p:CodesignKey="Apple Distribution: Your Name (TEAMID)" \
  -p:CodesignProvision="YourProfileName"
```

If you use VS Code on Windows for .NET MAUI or Uno Platform, its Remote - SSH extension uses native OpenSSH and reads `~/.ssh/config` (including `ProxyCommand`).

## What this template doesn't handle

- **Code signing and TestFlight upload in CI:** `.github/workflows/ios.yml` builds for the simulator and compiles an unsigned Release `ios-arm64` bundle with no Apple account. To sign and upload to TestFlight in CI, add your `.p12` certificate, provisioning profile, and `dotnet publish -p:ArchiveOnBuild=true` step, or sign on a rented Mac using the command above.
- **App extensions** (widgets, notification service extensions, share extensions, watch apps): Each extension target needs its own Bundle ID and provisioning profile when signing.
- **Gitignored files (Firebase `GoogleService-Info.plist`, `.env`, private NuGet feeds):** Not present in CI unless decoded from a repository secret or configured in `nuget.config` before `dotnet build`.
- **Visual Studio Pair to Mac over `ProxyCommand` or key-only SSH:** Visual Studio's Pair to Mac uses `SSH.NET`, not system `ssh.exe`, so it ignores `~/.ssh/config` and `ProxyCommand` ([Microsoft Q&A #1531655](https://learn.microsoft.com/en-my/answers/questions/1531655/connect-to-mac-using-proxy), [dotnet/macios#16437](https://github.com/dotnet/macios/issues/16437)) and prompts for a macOS password on first pairing.
- **iOS 14 and earlier or Mono runtime on .NET 11:** .NET 11 iOS apps run on CoreCLR and require a minimum deployment target of iOS 15.0 ([.NET 11 release notes](https://github.com/dotnet/macios/wiki/.NET-11-release-notes)). Stay on `.NET 10` if your app still requires Mono or iOS 12.2 to 14.

## What runs on GitHub's Macs and what it costs

| Job | Runner | Needs Apple account? | Output artifact |
| --- | --- | --- | --- |
| `simulator` | `xcode-27` (Apple silicon, macOS 27.0.1, Xcode 27.2) | No | `ios-simulator-screenshot` (`simulator.png`) |
| `unsigned` | `xcode-27` (Apple silicon, macOS 27.0.1, Xcode 27.2) | No | `ios-unsigned-app` (`TinyMaui-unsigned.app.zip`) |

On public repositories, GitHub's standard `xcode-27` and `macos-26` runners are free ([GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)). Larger runners (`-large`, `-xlarge`) are billed even in public repositories. On private repositories, standard macOS runners cost **US$0.062 per minute** rounded up to whole minutes after your plan's monthly included compute allowance ([runner pricing](https://docs.github.com/en/billing/reference/actions-runner-pricing)).

## Versions that belong together (checked December 29, 2026)

Every `.NET for iOS` release requires one matching Xcode version. On GitHub's `xcode-27` runner, finished Xcode `27.2` and iOS `27.2` simulators are pre-installed (Xcode `27.3` on that image is Release Candidate without a listed iOS 27.3 simulator; [xcode-27-arm64-Readme.md](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)). GitHub's `macos-latest` (`macos-26`) image ships Xcode `26.6` ([macos-26-arm64-Readme.md](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md)).

| Target Xcode | Where it runs | .NET 11 SDK + workload set | .NET 10 (LTS) SDK + workload set | Source |
| --- | --- | --- | --- | --- |
| **Xcode 27.3** | Dedicated Mac with Xcode 27.3 | `11.0.101` + `11.0.101.2` (`iOS 27.3.11109`) | `10.0.405` + `10.0.405.2` (`iOS 27.3.10074`) | [macios .NET 11](https://github.com/dotnet/macios/releases/tag/dotnet-11.0.1xx-xcode27.3-11109), [.NET 10](https://github.com/dotnet/macios/releases/tag/dotnet-10.0.1xx-xcode27.3-10074) |
| **Xcode 27.2** | GitHub `xcode-27` (this template) | `11.0.101` + `11.0.101.1` (`iOS 27.2.11078`) | `10.0.405` + `10.0.405.1` (`iOS 27.2.10029`) | [macios .NET 11](https://github.com/dotnet/macios/releases/tag/dotnet-11.0.1xx-xcode27.2.11078), [.NET 10](https://github.com/dotnet/macios/releases/tag/dotnet-10.0.1xx-xcode27.2.10029) |
| **Xcode 26.6** | GitHub `macos-latest` / `macos-26` | Not supported (.NET 11 requires Xcode 27.2+) | `10.0.401` + `10.0.401` (`iOS 26.5.10318`) | [macios .NET 10](https://github.com/dotnet/macios/releases/tag/dotnet-10.0.1xx-xcode26.5-10318) |

Pinned GitHub Actions in `.github/workflows/ios.yml` (checked December 29, 2026): `actions/checkout@v7.0.1` and `actions/upload-artifact@v7.0.2`.

## Mistakes that really break builds

- **Xcode and workload mismatch.** Installing workload set `11.0.101.2` (which requires Xcode 27.3) on a runner with Xcode 27.2 or 26.6 fails SDK detection. Pin `--version` on `dotnet workload install` to match `xcodebuild -version`.
- **Missing `UIScene` on Xcode 27.** Projects created on older .NET 10 or .NET 9 templates compile with Xcode 27 but crash at launch unless `SceneDelegate` and `UIApplicationSceneManifest` are added ([dotnet/macios#26837](https://github.com/dotnet/macios/issues/26837)).
- **`UseMonoRuntime=true` on .NET 11.** CoreCLR replaced Mono on iOS in .NET 11; leaving `UseMonoRuntime=true` in your `.csproj` fails with `NETSDK1242` ([.NET 11 release notes](https://github.com/dotnet/macios/wiki/.NET-11-release-notes)).
- **Installing `.NET` into `/usr/local/share/dotnet` without `sudo`.** The macOS `.pkg` installer and `brew install --cask dotnet-sdk` write to a protected directory, forcing `sudo dotnet workload install` ([Microsoft workload docs](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-workload-install)). Using `dotnet-install.sh --install-dir "$HOME/.dotnet"` avoids `sudo`.
- **Wrong `RuntimeIdentifier` on Apple silicon.** Debug simulator builds on Apple silicon need `-r iossimulator-arm64`; device Release builds need `-r ios-arm64` (and `-p:EnableCodeSigning=false` when building unsigned).
- **Silent offline CLI builds.** When running remote `dotnet build` from Windows, `ContinueOnDisconnected` defaults to `true` in [`Xamarin.Messaging.targets`](https://github.com/dotnet/macios/blob/main/msbuild/Xamarin.iOS.Tasks.Windows/Xamarin.Messaging.targets), so a failed Mac connection emits a `VSX1000` warning instead of failing unless you pass `-p:ContinueOnDisconnected=false`.

## Other ways to build .NET MAUI or Uno for iOS without a Mac

- **CI without renting a machine:** GitHub Actions (this template), [Codemagic](https://codemagic.io/pricing/) (250 free monthly minutes for individuals), [Azure Pipelines](https://learn.microsoft.com/en-us/azure/devops/pipelines/agents/hosted) (Microsoft-hosted macOS agents), or [Xcode Cloud](https://developer.apple.com/xcode-cloud/) (25 compute hours/month included with the Apple Developer Program).
- **Other cloud Mac providers:** [MacRun](https://macrun.dev/guides/dotnet-maui-ios-without-mac), [SoloRack](https://solorack.com/blog/dotnet-maui-ios-app-from-windows), [My Remote Mac](https://docs.myremotemac.com/ci-cd/ios-dotnet-development), [MacStadium](https://www.macstadium.com/), and [MacinCloud](https://www.macincloud.com/). If you specifically need Visual Studio's Pair to Mac wizard or JetBrains Rider's Connect to Mac over direct port 22 with a macOS password, check that the host exposes direct SSH port 22 and password sign-in before ordering.

We're [Roomier](https://roomier.dev), and we rent out Macs. When CI screenshots aren't enough and you need to tap through your app in the iPhone simulator or fix signing interactively, a rented Mac mini M6 in Calgary gives you the whole machine (12 cores, 16 GB of memory, 245 GB of disk with 130 GB free, macOS 27, Xcode 27.3, iPhone simulator, Homebrew, Git, and Node.js pre-installed) with a browser desktop on Windows and key-based SSH (`npx -y roomier ssh`). `npx -y roomier up` doesn't support .NET MAUI or Uno, so install .NET into `$HOME/.dotnet` over SSH, copy your code with `npx -y roomier bring`, build with `dotnet`, and open the desktop in your browser. US$139 a month, US$59 a week, or [US$15 a day](https://roomier.dev/mac/order?for=day&from=github); cancel a month any day and [only pay for the days you had it](https://roomier.dev/mac/order?for=month&from=github).

**This workflow on a Mac of your own:** it took 9 min 30 s on GitHub's standard Mac and 2 min 38 s on our Mac mini M6. After one changed line, it took 1 min 29 s there. One run each, without the wait for a Mac. Both jobs count. [What was the same, and what wasn't](https://github.com/Meridian-15/ios-build-times/blob/main/whole-workflows/README.md). In a private repository, `npx -y roomier runner` connects a [rented M6](https://roomier.dev/mac/order?for=month&from=github), and `runs-on: roomier` sends the job there. In a public one, stay with GitHub's Macs: they're free.

## What was checked

Checked locally with `ci/selftest.sh`: `bash -n` on all scripts, `plutil -lint` and `UIScene` keys in `Info.plist`, `.github/workflows/ios.yml` YAML parsing, `ci/xcode.sh` version selection (skipping Release Candidate symlinks), and dry-run bundle/screenshot handling with spaced app names.

Verified in [run 52634762200](https://github.com/Meridian-15/maui-ios-without-mac/actions/runs/52634762200) on `xcode-27` (Apple silicon, Xcode 27.2, .NET SDK 11.0.101, workload set 11.0.101.1):

| Job | Result | Time once a Mac started |
| --- | --- | --- |
| `simulator` | Installed .NET and MAUI, built with 0 warnings, opened the app on an iPhone 18 Pro Max (iOS 27.2), saved `simulator.png` | 6 min 34 s |
| `unsigned` | Built the Release app for `ios-arm64` without signing (10.7 MB zipped) | 2 min 56 s |

**Not tried:** signing, TestFlight, Uno Platform, and the .NET 10 versions in the table above. GitHub had no `xcode-27` Mac free on the first try that evening, so the run waited about half an hour and was started twice.

---

Made by [Roomier](https://roomier.dev), Meridian 15 Ltd., Calgary, Canada. Contact: hello@roomier.dev. [MIT License](LICENSE).
