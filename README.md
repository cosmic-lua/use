# use

The page at https://use.cosmic.as: a place to read, write and run things, in one browser tab. It shows windows of text in columns, in the
way of the editor Acme. The machine behind it is [cosmic](https://github.com/cosmic-lua/cosmic), compiled to WebAssembly, and its programs are in Teal.

- `static/` is the page. `app.js` takes the messages of the programs, and the modules in `page/` draw the windows and report what a person does. `worker.js` starts the machine, which also
  keeps the person's keys, signs in to services, such as GitHub (`home/services.json`), and is a node of their tailnet.
  `tailnet.js` and `tailnet.tl` are the node that the page had before. Nothing uses them.
- `static/home/` has the files that the machine gets in `/use`, among them all programs of the page: `apps/windows` holds the windows,
  and each other folder of `apps` is an app. `home.md` is the first text that a person sees. It lists the parts of the guide in `guide/`,
  and `practice/` has the file that the guide works with. The app `Guide` shows the first parts step by step (`lib/tour.tl`). If you change what the page does, change the part of the guide that describes it. The files in `/mnt` have no part in the guide: each service gives its own `README`, a text in its module (`lib/acme_readme.tl`, `lib/github_files.tl`, `lib/marks.tl`, `lib/snarf.tl`). A person
  copies a file to their home folder to change it. [`static/boot.tl`] binds the folders there, such as `~/apps`, before those in `/use`, with the script `namespace`.
- [`static/home/lib/host.tl`] names each message between the program of the windows and the page, for another host or a test.
- `mac/` is the same page as an app for the Mac, in Swift. The machine runs inside the app, and the app draws the windows itself.
- `static/home/tests/` has the tests of these programs. `tests/` has the few tests that need a browser.
- `cmd/` has the programs of this repository. `cmd/dev` serves the page while you edit it. `cmd/site` makes what is published, with the pages of
  the documentation: `/docs`, `/errors`, `/guides` and `/help`. `cmd/deploy` publishes it. `cmd/sign_in` is the Worker that passes the sign-in to
  GitHub on, because a page cannot read the answers of github.com. It stores nothing. `site/` has the modules of these programs.
- `ios/` is the app for the iPhone and the iPad. `cmd/ios` compiles it and sends it to TestFlight.
- `icon/` has the drawings of the app's icon. `app.svg` has round corners, for [`static/cosmic-192.png`] and [`static/cosmic-512.png`]. `square.svg` is
  for [`static/cosmic-square-512.png`]: iPhone and Android cut the corners themselves.
  A browser tab shows [`static/cosmic-glyph.svg`], the icon in one color: dark in light mode, light in dark mode. `glyph-small.svg` is the same without the sun, for less than 16 pixels, in the color of the text around it.
- [`bin/cosmic`] is the cosmic that makes and runs all of this. The file `cosmic.pin` beside it names the release.

## Change it and look at it

```sh
bin/cosmic cmd/dev
```

The page is then at http://localhost:8190. The first start makes the parts that the page needs from cosmic. After you save a file in `static/`, the
page shows the change. A stylesheet takes effect at once. An app, a view or a text in `static/home/` goes to the running page: a window that runs the
app by its name runs it again. Any other file loads the page again, such as a module in `lib/` or the app `windows`. The page also shows the faults of its Teal programs.

With `?new` at the end of the address (http://localhost:8190/?new, https://use.cosmic.as/?new), each load starts a new machine. It has only the files that come
with the page, and the browser does not store its disk or its keys.

With `/~NAME` as the address (http://localhost:8190/~work), the page opens the environment `NAME`, which has its own disk, keys and lock. In the apps, each environment has a folder of its own ([`mac/Sources/Host/Folders.swift`]). `Switch NAME` opens it in all of them.

To change cosmic too, name the cosmic of a checkout. Build it once for all systems, because the page needs its WebAssembly core:

```sh
(cd ../cosmic && bin/zig build boot -Dboot-cores=all)
COSMIC_TOOL=../cosmic/bin/cosmic bin/cosmic cmd/dev
```

A saved Teal file of cosmic then builds that cosmic, makes the parts again and loads the page. After a change of its C code or of
`js/core.js`, run `bin/zig build` as above.

The app for the Mac comes from TestFlight. To make and test it here, you need a Mac with Xcode, and the machine of the app from the release of cosmic. `check`
tests its windows, and `sandbox` makes the app and opens it once, on a Mac that has never used it:

```sh
mkdir -p o/native
curl -fsSL "$(sed -n '2s,cosmic$,native-host.tar.gz,p' bin/cosmic.pin)" | tar -xz -C o/native
bin/cosmic cmd/machine/main.tl o/native
bin/cosmic cmd/mac/main.tl check && bin/cosmic cmd/mac/main.tl sandbox
```

After a change of the programs of the page, run `o/machine/cosmic cmd/machine/main.tl` before `check`. It compiles them again for the app.

To test a change of cosmic in the app, make its machine from a checkout:

```sh
(cd ../cosmic && bin/zig build native-host --prefix o/native)
../cosmic/bin/cosmic cmd/machine/main.tl ../cosmic/o/native
```

It keeps its files in its container, `~/Library/Containers/as.cosmic.app`. The keys and sign-ins of a person are in `keys.db` there, which is encrypted with a key in
the keychain. `Lock` encrypts the disk with a key that only Touch ID or the password of this Mac gives.

## Check it

```sh
bin/cosmic check && bin/cosmic test cmd site && bin/cosmic cmd/site check
(cd static/home && COSMIC_TREE=. COSMIC_TEST_SANDBOX=0 USE_ROOT=../.. DESK_CACHE=/tmp/desk-cache ../../bin/cosmic test --jobs 8 tests)
```

`DESK_CACHE` is a folder where the tests share the programs that they compile. Without it, or in the sandbox of a test, each test compiles them again,
which takes most of its time.

`apps/windows` holds all state of the page and decides everything, so its tests need no browser. `tests/desk.tl` starts it and plays the page: it
sends the presses and lines of a person, and reads what the page would show. Most take less than half a second. For an agent, `tests/model.tl` also plays
the model. Write a test in this way unless it is about the browser itself: the selection, focus, sizes, storage or keys at the network.

```sh
bin/cosmic cmd/site make
export COSMIC_BROWSER=google-chrome COSMIC_TEST_SANDBOX=0
bin/cosmic test --all tests
```

These few tests need Chrome or Chromium (all but `boot_test.tl` and `site_test.tl`), and the site that `cmd/site make` makes. [`tests/page.tl`] says how to write one. `--all` runs them all again,
because cosmic does not see that the site or a file of the page has changed. `bin/cosmic test --all tests/phone_test.tl` runs one file.

## Publish it

`cmd/site make` also compiles the programs that each start runs, and the modules in `lib/` ([`site/builds.tl`]), so that a browser does not have to. `cmd/dev`
does the same when a page asks for them.

A push to `main` runs the workflow `site`. It runs the checks and the tests without a browser, and publishes the site if they pass. A pull
request also runs the browser tests, and the workflow `weekly` runs all tests, also those of the apps. https://use.cosmic.as/commit.txt
names the commit that is published. After that, a page that is open can need a new load.
The browser of each visitor keeps the files of the page (`cosmic pack --page --app`), so the page also starts without a network.

The workflow `testflight` runs each day and sends the iPhone app and the Mac app to TestFlight, each only if it changed since its last upload
([`cmd/testflight/main.tl`]). It starts the workflows `ios` and `mac`, which a person or an agent can also start. App Store Connect must have the app first, with the
bundle ID that the Xcode project names, and an internal group in its TestFlight tab, which then gets each build. The environment `apple` holds its key
of App Store Connect ([`cmd/ios/testflight.tl`] names the variables):

```sh
gh workflow run ios.yml                 # sign the app and send it
gh workflow run ios.yml -f what=build   # only compile it
gh workflow run ios.yml -f what=builds  # say what Apple did with the last builds
```

A pull request that changes the source that Xcode compiles for the iPhone app, or what makes that source, also compiles the app.

The Mac app goes to TestFlight as the macOS platform of the same app, after its tests: `gh workflow run mac.yml -f upload=true`. App Store Connect
must have that platform first. This app runs in the App
Sandbox, so it cannot start Claude Code. It uses the service of Claude Code and the
`cosmic machine --page` that the person starts (static/home/guide/07-agents.md).

## Move to a new cosmic

[`bin/cosmic.pin`] names the cosmic of the page and the apps, a prerelease. The workflow `pin` moves it: it looks for a newer prerelease after each change that lands here, and
by a schedule, and tests it on a branch `pin/COMMIT` with the workflows `site`, `mac` and `ios`. If they pass, it merges the branch and publishes the site
([`cmd/pin/main.tl`]). `gh workflow run pin.yml` starts it at once.

If one of them fails, its failed jobs run once more. If they fail again, the branch stays and the run of `pin` fails. Each later prerelease gets a branch and a test of its own,
and when one passes, the branches are deleted.

A change in cosmic that breaks something here needs a change here in the same move. Push that change, reviewed, to a branch `for-cosmic/NUMBER`, where NUMBER is the
pull request of cosmic, before that pull request lands. Open no pull request here: it cannot pass with the old cosmic. `pin` merges the branch into `pin/COMMIT` if the
prerelease has that pull request, and deletes it after the move. If the branch conflicts, each run of `pin` fails until you merge main, or the other `for-cosmic` branch,
into it. If `pin/COMMIT` failed before you pushed, the change waits for the next prerelease, or delete `pin/COMMIT` and start `pin`.
`pin` cannot merge a change of `.github/workflows/`. Make such a move by hand.

To repair a move by hand:

1. Run `bin/cosmic release pin bin/cosmic.pin`, which takes the newest prerelease, on a branch of your own.
2. Run the checks above and change what they ask for.
3. Open a pull request with the pin and these changes.

Open a pull request that needs something new of cosmic only when the pin has it. To try it before that, set `COSMIC_TOOL` as above.

A commit message that says "cosmic PR N" means pull request N of cosmic.

[`bin/cosmic.pin`]: bin/cosmic.pin
[`bin/cosmic`]: bin/cosmic
[`cmd/ios/testflight.tl`]: cmd/ios/testflight.tl
[`cmd/pin/main.tl`]: cmd/pin/main.tl
[`cmd/testflight/main.tl`]: cmd/testflight/main.tl
[`mac/Sources/Host/Folders.swift`]: mac/Sources/Host/Folders.swift
[`site/builds.tl`]: site/builds.tl
[`static/boot.tl`]: static/boot.tl
[`static/cosmic-192.png`]: static/cosmic-192.png
[`static/cosmic-512.png`]: static/cosmic-512.png
[`static/cosmic-glyph.svg`]: static/cosmic-glyph.svg
[`static/cosmic-square-512.png`]: static/cosmic-square-512.png
[`static/home/lib/host.tl`]: static/home/lib/host.tl
[`tests/page.tl`]: tests/page.tl
