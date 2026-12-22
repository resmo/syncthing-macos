## Reporting Bugs

Please file bugs in the [Github Issue
Tracker](https://github.com/syncthing/syncthing-macos/issues). Include at
least the following:

 - What happened

 - What did you expect to happen instead of what *did* happen, if it's
   not crazy obvious

 - What operating system, operating system version and version of
   Syncthing you are running

 - The same for other connected devices, where relevant

 - Screenshot if the issue concerns something visible in the GUI

 - Log entries, where possible and relevant: Syncthing's own log is
   `~/Library/Application Support/Syncthing/syncthing.log`; the app logs to
   the macOS log (Console.app, subsystem
   `com.github.xor-gate.syncthing-macosx`)

If you're not sure whether something is relevant, erring on the side of
too much information will never get you yelled at. :)

## Contributing Code

Every contribution is welcome. If you want to contribute but are unsure
where to start, any open issues are fair game! Feel free to open a github issue
 if you have an idea so we can discuss.

### Branches

* `v2` is the main branch. Base your work on it and open pull requests against it.
  Every merge to `v2` can become a release (see "Release management" in the README),
  so it is never rebased or force-pushed.
* `v1` holds the old Syncthing v1 app and gets no more changes.
* `automation/…` and `weblate-…` branches are created by bots (Syncthing version
  bumps and translations).
* Name your own branches after the change, e.g. `fix/proxy-restart` or
  `feature/issue-<id>`.

### Pull requests

* Run `make test` before opening a pull request; the CI runs it as well.
* Commit messages follow the style `type(scope): summary`, e.g.
  `fix(daemon): …`, `chore(l10n): …`, `docs: …`.
* The README describes the source files and how a release is made.

### Translations

Translations are done on [Hosted Weblate](https://hosted.weblate.org/engage/syncthing/),
not by editing the `.lproj` files by hand. If your change adds a new text to the
user interface, add it to `syncthing/en.lproj/Localizable.strings` so it reaches the
translators.

## Licensing

All contributions are made available under the same license as the already
existing material being contributed to. For most of the project and unless
otherwise stated this means MIT, but there are exceptions:

- Third-party code is copyright by and licensed from its original authors:
  [Sparkle](https://github.com/sparkle-project/Sparkle) (fetched by Xcode as a
  Swift package) and [create-dmg](https://github.com/create-dmg/create-dmg)
  (MIT, the git submodule under `3thparty/`). Contributions to them should be
  made to the original projects, not here.

Regardless of the license in effect, you retain the copyright to your
contribution.

