# Veyl privacy

Veyl has no accounts, analytics, ads or network code. It does not send data anywhere.

Stored on your Mac only:

- The names, bundle identifiers and file paths of the apps you choose, and your settings (user preferences).
- If you set a Veyl password, a salted PBKDF2-SHA256 hash of it (Keychain). The password itself is not stored.

To lock apps, Veyl reads running app identifiers, window positions and the time since your last input. It does not read window contents, screen pixels or what you type into other apps. Touch ID and Mac password checks are handled by macOS.

For general questions, use [Veyl support](https://github.com/vikas-6/Veyl/issues). Keep personal information out of public reports.

The notification guide uses the protected app list already stored in Veyl. Opening Notifications launches System Settings. Veyl does not read message content, inspect notification preferences or track whether you completed setup.
