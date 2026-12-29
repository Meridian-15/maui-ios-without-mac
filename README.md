# How do I build a .NET MAUI or Uno iOS app from Windows without owning a Mac?

Use GitHub Actions' free standard macOS runners (`xcode-27`) to compile your iOS app, boot an iPhone simulator, save a screenshot, and verify an unsigned Release device build on every push without an Apple account. When you need an interactive iPhone simulator or hands-on signing, rent a Mac over SSH and install .NET into `$HOME/.dotnet` without `sudo`.

Visual Studio 2026 removed [iOS Hot Restart](https://learn.microsoft.com/en-us/dotnet/maui/ios/hot-restart?view=net-maui-10.0) and Visual Studio for Mac was retired on August 31, 2024, so every Windows .NET MAUI and Uno Platform iOS build now runs on a macOS machine with Xcode.

## What runs on every push

| Job | Runner | Needs Apple account? | Output artifact |
| --- | --- | --- | --- |
| `simulator` | `xcode-27` (Apple silicon, macOS 27.0.1, Xcode 27.2) | No | `ios-simulator-screenshot` (`simulator.png`) |
| `unsigned` | `xcode-27` (Apple silicon, macOS 27.0.1, Xcode 27.2) | No | `ios-unsigned-app` (`TinyMaui-unsigned.app.zip`) |

On public repositories, GitHub's standard `xcode-27` and `macos-26` runners are free ([GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)). On private repositories, standard macOS runners cost US$0.062 per minute after your plan's monthly included allowance ([runner pricing](https://docs.github.com/en/billing/reference/actions-runner-pricing)).

## Copy-paste steps for an existing .NET MAUI or Uno app

1. **Copy the workflow and scripts** from this repository into yours:

```text
.github/workflows/ios.yml
ci/xcode.sh
ci/install-dotnet.sh
ci/simulator.sh
ci/build-unsigned.sh
```

On Linux, macOS, or Git Bash on Windows, mark the scripts executable before committing:

```sh
git update-index --chmod=+x ci/*.sh
```

2. **Point `PROJECT_PATH` and `TARGET_FRAMEWORK` at your project** in `.github/workflows/ios.yml`. For an Uno Platform or plain `.NET for iOS` project, pass `ios` instead of `maui` to `ci/install-dotnet.sh`.
3. **Adopt the Xcode 27 `UIScene` lifecycle.** Apple requires iOS apps built with Xcode 27 to use `UIScene`, or they crash at launch ([dotnet/macios#26837](https://github.com/dotnet/macios/issues/26837)). Add `Platforms/iOS/SceneDelegate.cs` (`[Register("SceneDelegate")] public class SceneDelegate : MauiUISceneDelegate { }`) and the `UIApplicationSceneManifest` block in `Platforms/iOS/Info.plist`, as shown in `TinyMaui/`.
4. **Push to `main`.** Open **Actions**, wait for the `simulator` and `unsigned` jobs to finish, and download `ios-simulator-screenshot` to see `simulator.png`.

## Versions that belong together (checked December 29, 2026)

Every `.NET for iOS` release requires one matching Xcode version. On GitHub's `xcode-27` runner, finished Xcode `27.2` and iOS `27.2` simulators are pre-installed (Xcode `27.3` on that image is currently Release Candidate without a listed iOS 27.3 simulator; [xcode-27-arm64-Readme.md](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)). GitHub's `macos-latest` (`macos-26`) image ships Xcode `26.6` ([macos-26-arm64-Readme.md](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md)).

| Target Xcode | Where it runs | .NET 11 SDK + workload set | .NET 10 (LTS) SDK + workload set | Source |
| --- | --- | --- | --- | --- |
| **Xcode 27.3** | Dedicated Mac with Xcode 27.3 | `11.0.101` + `11.0.101.2` (`iOS 27.3.11109`) | `10.0.405` + `10.0.405.2` (`iOS 27.3.10074`) | [macios .NET 11](https://github.com/dotnet/macios/releases/tag/dotnet-11.0.1xx-xcode27.3-11109), [.NET 10](https://github.com/dotnet/macios/releases/tag/dotnet-10.0.1xx-xcode27.3-10074) |
| **Xcode 27.2** | GitHub `xcode-27` (this template) | `11.0.101` + `11.0.101.1` (`iOS 27.2.11078`) | `10.0.405` + `10.0.405.1` (`iOS 27.2.10029`) | [macios .NET 11](https://github.com/dotnet/macios/releases/tag/dotnet-11.0.1xx-xcode27.2-11078), [.NET 10](https://github.com/dotnet/macios/releases/tag/dotnet-10.0.1xx-xcode27.2-10029) |
| **Xcode 26.6** | GitHub `macos-latest` / `macos-26` | Not supported (.NET 11 requires Xcode 27.2+) | `10.0.401` + `10.0.401` (`iOS 26.5.10318`) | [macios .NET 10](https://github.com/dotnet/macios/releases/tag/dotnet-10.0.1xx-xcode26.5-10318) |

Pinned GitHub Actions in `.github/workflows/ios.yml` (checked December 29, 2026): `actions/checkout@v7.0.1` and `actions/upload-artifact@v7.0.2`.

## Mistakes that really break builds

- **Xcode and workload mismatch.** Installing the latest workload set (`11.0.101.2`, which requires Xcode 27.3) on a runner with Xcode 27.2 or 26.6 fails SDK detection. Always pin `--version` on `dotnet workload install` to match `xcodebuild -version`.
- **Missing `UIScene` on Xcode 27.** Projects created on older .NET 10 or .NET 9 templates compile with Xcode 27 but crash immediately on launch unless `SceneDelegate` and `UIApplicationSceneManifest` are added ([dotnet/macios#26837](https://github.com/dotnet/macios/issues/26837)).
- **`UseMonoRuntime=true` on .NET 11.** CoreCLR replaced Mono on iOS in .NET 11; leaving `UseMonoRuntime=true` in your `.csproj` fails with `NETSDK1242`, and minimum `SupportedOSPlatformVersion` is now `15.0` ([.NET 11 release notes](https://github.com/dotnet/macios/wiki/.NET-11-release-notes)).
- **Installing `.NET` into `/usr/local/share/dotnet` without `sudo`.** The macOS `.pkg` installer and `brew install --cask dotnet-sdk` write to a protected folder, which forces `sudo dotnet workload install` ([Microsoft workload docs](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-workload-install)). Using `dotnet-install.sh --install-dir "$HOME/.dotnet"` avoids `sudo` completely.
- **Wrong `RuntimeIdentifier` on Apple silicon.** Debug simulator builds on an Apple silicon Mac need `-r iossimulator-arm64`; device Release builds need `-r ios-arm64` (and `-p:EnableCodeSigning=false` when building unsigned).
- **Expecting Pair to Mac to read `~/.ssh/config` or `ProxyCommand`.** Visual Studio's Pair to Mac uses `SSH.NET`, not system `ssh.exe`, so it ignores `~/.ssh/config` and `ProxyCommand` ([Microsoft Q&A #1531655](https://learn.microsoft.com/en-my/answers/questions/1531655/connect-to-mac-using-proxy), [dotnet/macios#16437](https://github.com/dotnet/macios/issues/16437)). Its UI dialog also has no SSH port field and prompts for a macOS password on first pairing ([Microsoft Pair to Mac docs](https://github.com/dotnet/docs-maui/blob/main/docs/ios/pair-to-mac.md)).
- **Silent offline CLI builds.** When running remote `dotnet build` from Windows, `ContinueOnDisconnected` defaults to `true` in [`Xamarin.Messaging.targets`](https://github.com/dotnet/macios/blob/main/msbuild/Xamarin.iOS.Tasks.Windows/Xamarin.Messaging.targets), so a failed Mac connection can emit a `VSX1000` warning instead of failing unless you pass `-p:ContinueOnDisconnected=false`.

## Building on a remote Mac over SSH without `sudo`

If you have SSH access to a Mac running Xcode 27.3 with a standard user account, you can keep editing in Visual Studio or VS Code on Windows and run the iOS build directly on the Mac:

1. **Install .NET and the workload into `$HOME/.dotnet` (no `sudo`):**

```sh
curl -sSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
bash /tmp/dotnet-install.sh --version 11.0.101 --install-dir "$HOME/.dotnet"
export DOTNET_ROOT="$HOME/.dotnet"
export PATH="$HOME/.dotnet:$HOME/.dotnet/tools:$PATH"
dotnet workload install maui --version 11.0.101.2
```

Add the two `export` lines to `~/.zshrc` on the Mac. For `.NET 10` LTS, use `10.0.405` and `10.0.405.2`. For Uno Platform or plain `.NET for iOS`, replace `maui` with `ios`.

2. **Copy your project over SSH or pull from Git**, then build or launch in the Simulator ([Microsoft iOS CLI docs](https://github.com/dotnet/docs-maui/blob/main/docs/ios/cli.md)):

```sh
dotnet build TinyMaui/TinyMaui.csproj -f net11.0-ios -c Debug -r iossimulator-arm64
dotnet build -t:Run -f net11.0-ios
```

3. **Publish a signed `.ipa` for TestFlight or the App Store** (requires an Apple Developer Program membership, US$99/year; [Microsoft publish CLI docs](https://github.com/dotnet/docs-maui/blob/main/docs/ios/deployment/publish-cli.md)):

```sh
dotnet publish TinyMaui/TinyMaui.csproj -f net11.0-ios -c Release -r ios-arm64 \
  -p:ArchiveOnBuild=true \
  -p:CodesignKey="Apple Distribution: Your Name (TEAMID)" \
  -p:CodesignProvision="YourProfileName"
```

If you use VS Code on Windows for .NET MAUI or Uno Platform, its Remote - SSH extension uses native OpenSSH and reads `~/.ssh/config` (including `ProxyCommand`).

## Renting a Mac, and other options

When CI artifacts aren't enough and you need the live iPhone simulator or interactive signing, [Roomier](https://roomier.dev/mac/order?for=day) rents a whole Mac mini M6 in Calgary (12 cores, 16 GB memory, 245 GB disk with 130 GB free, macOS 27, Xcode 27.3, iPhone simulator, Homebrew, Git, and Node.js pre-installed) with a browser desktop on Windows and key-based SSH (`npx -y roomier ssh`, standard user by default or administrator access on request at the same price with 12 GB memory) for US$15 a day, US$59 a week, or US$139 a month, cancel anytime and you only pay for the days you had it. Note that `npx -y roomier up` doesn't support .NET MAUI or Uno Platform, so use `npx -y roomier bring` and the SSH `dotnet` commands above.

Other options depending on what you need:

- **CI without renting a machine:** GitHub Actions (this template), [Codemagic](https://codemagic.io/pricing/) (250 free monthly minutes for individuals), [Azure Pipelines](https://learn.microsoft.com/en-us/azure/devops/pipelines/agents/hosted) (Microsoft-hosted macOS agents), or [Xcode Cloud](https://developer.apple.com/xcode-cloud/) (25 hours/month included with the Apple Developer Program).
- **Other cloud Mac providers:** [MacRun](https://macrun.dev/guides/dotnet-maui-ios-without-mac), [SoloRack](https://solorack.com/blog/dotnet-maui-ios-app-from-windows), [My Remote Mac](https://docs.myremotemac.com/ci-cd/ios-dotnet-development), [MacStadium](https://www.macstadium.com/), and [MacinCloud](https://www.macincloud.com/). If you specifically need Visual Studio's Pair to Mac wizard or JetBrains Rider's Connect to Mac over direct port 22 with a macOS password and administrator rights, check that the host exposes direct SSH port 22 and password sign-in before ordering.

---

Made by [Roomier](https://roomier.dev), Meridian 15 Ltd., Calgary, Canada. Contact: hello@roomier.dev. [MIT License](LICENSE).
