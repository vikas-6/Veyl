# Contributing to Veyl

Start with the [build instructions](README.md#build-from-source). Use a non-sensitive app such as Calculator when testing. A local build uses the same preferences and Keychain service as the installed app, so use a separate macOS test account for password changes.

## Follow an app switch

1. A workspace event reaches Guardian. Check the protected bundle identifier before starting a challenge.
2. WindowGuard tracks window geometry while Guardian asks macOS to hide the app. A newly opened window may arrive after the first request.
3. The unlock panel handles the current request. If the user switches targets, an old callback must never unlock the new target.
4. Access records the active app. On departure, the grace timer starts and Guardian asks the app to hide immediately.

## Before opening a pull request

- Keep each change focused. Explain the behavior you changed and how someone else can reproduce it.
- Add a policy case in `Tests/main.swift` for timing changes. Use `Tests/Interface.swift` for panel layout and settings checks.
- Run `./build.sh` and `./test.sh`. For UI changes, check the compact window, Reduce Motion and Reduce Transparency.
- Test switching away, cancelling authentication, returning during grace and locking the screen. Verify that delayed callbacks do not reveal the wrong app.
- Keep signing identities, personal app lists and release binaries out of Git. Report sensitive issues privately to the maintainer.
