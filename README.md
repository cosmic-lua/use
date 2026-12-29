# use

The page at https://use.cosmic.as: a place to read, write and run things, in one browser tab. It shows windows of text in columns, in the
way of the editor Acme. The machine behind it is [cosmic](https://github.com/cosmic-lua/cosmic), compiled to WebAssembly, and its programs are in Teal.

- `static/` is the page. `app.js` draws the windows and reports what a person does. `worker.js` starts the machine. `services.js` stores and renews the tokens of the
  services that a person signs in to, such as GitHub (`home/services.json`).
  `tailnet.js` starts the node of a tailnet (`tailnet.tl`) beside the machine, and leads the connections of programs to it.
- `static/home/` has the files that a person finds in their home folder, among them all programs of the page: `apps/windows` holds the windows,
  and each other folder of `apps` is an app. `home.md` is the first text that a person sees. It lists the parts of the guide in `guide/`,
  and `practice/` has the file that the guide works with. The app `Guide` shows the first parts step by step (`lib/tour.tl`). If you change what the page does, change the part of the guide that describes it. A person
  can change each file in the page.
- [`static/home/lib/host.tl`] names each message between the program of the windows and the page, for another host or a test.
- `mac/` is the same page as an app for the Mac, in Swift. The machine runs inside the app, and the app draws the windows itself.
- `static/home/tests/` has the tests of these programs. `tests/` has the few tests that need a browser.
- `cmd/` has the programs of this repository. `cmd/dev` serves the page while you edit it. `cmd/site` makes what is published, with the pages of
  the documentation: `/docs`, `/errors`, `/guides` and `/help`. `cmd/deploy` publishes it. `cmd/sign_in` is the Worker that passes the sign-in to
  GitHub on, because a page cannot read the answers of github.com. It stores nothing. `site/` has the modules of these programs.
- `cmd/bridge/` lets the Claude Code or the Antigravity of a computer be the agent in a window (cmd/bridge/README.md).
- `ios/` is the app for the iPhone and the iPad, for now one screen. `cmd/ios` compiles it and sends it to TestFlight.
- `icon/` has the drawings of the app's icon. `app.svg` has round corners, for [`static/cosmic-192.png`] and [`static/cosmic-512.png`]. `square.svg` is
  for [`static/cosmic-square-512.png`]: iPhone and Android cut the corners themselves. A browser tab shows [`static/cosmic.svg`], a simpler drawing
  for small sizes, or the PNG if it cannot read SVG.
  [`static/cosmic-glyph.svg`] is the icon in one color: that of the text around it if the SVG stands in the HTML itself, and black in an `<img>`. `glyph-small.svg` is the same without the sun, for less than 16 pixels.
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

To change cosmic too, name the cosmic of a checkout. Build it once for all systems, because the page needs its WebAssembly core:

```sh
(cd ../cosmic && bin/zig build boot -Dboot-cores=all)
COSMIC_TOOL=../cosmic/bin/cosmic bin/cosmic cmd/dev
```

A saved Teal file of cosmic then builds that cosmic, makes the parts again and loads the page. After a change of its C code or of
`js/core.js`, run `bin/zig build` as above.

`bin/cosmic cmd/mac/main.tl install` puts the newest app for the Mac in `~/Applications` and opens it. GitHub makes it for each change of
main, and `gh` gets it.

To make the app here, you need a Mac with Apple's command line tools, and the machine of the app from a checkout of cosmic. `check` in place
of `make` tests the app:

```sh
(cd ../cosmic && bin/zig build native-host --prefix o/native)
../cosmic/bin/cosmic cmd/machine/main.tl ../cosmic/o/native
bin/cosmic cmd/mac/main.tl make && bin/cosmic cmd/mac/main.tl install made
```

It keeps its files in `~/Library/Application Support/use`, and the keys of a person in the keychain. `Lock` encrypts its files with a key
that only Touch ID or the password of this Mac gives. It cannot sign in to GitHub yet.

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

`cmd/site make` also compiles the programs that each start runs, and the modules in `lib/` ([`site/builds.tl`]), so that a browser does not have to. The page of `cmd/dev`
compiles them itself.

A push to `main` runs the workflow `site`. It runs the checks and the tests without a browser, and publishes the site if they pass. A pull
request also runs the browser tests. https://use.cosmic.as/commit.txt
names the commit that is published. After that, a page that is open can need a new load.
The browser of each visitor keeps the files of the page (`cosmic pack --page --app`), so the page also starts without a network.

The workflow `ios` sends the app to TestFlight when a person or an agent starts it, not at a push. App Store Connect must have the app first, with the
bundle ID that the Xcode project names, and an internal group in its TestFlight tab, which then gets each build. The environment `apple` holds its key
of App Store Connect ([`cmd/ios/testflight.tl`] names the variables):

```sh
gh workflow run ios.yml                 # sign the app and send it
gh workflow run ios.yml -f what=build   # only compile it
```

The Mac app goes to TestFlight as the macOS platform of the same app, after its tests. App Store Connect must have that platform first: `gh workflow run mac.yml -f upload=true`. That one runs in the App
Sandbox, so it cannot start Claude Code. It uses the bridge that the person starts (cmd/bridge/README.md).

A commit message that says "cosmic PR N" means pull request N of cosmic.

[`bin/cosmic`]: bin/cosmic
[`cmd/ios/testflight.tl`]: cmd/ios/testflight.tl
[`site/builds.tl`]: site/builds.tl
[`static/cosmic-192.png`]: static/cosmic-192.png
[`static/cosmic-512.png`]: static/cosmic-512.png
[`static/cosmic-glyph.svg`]: static/cosmic-glyph.svg
[`static/cosmic-square-512.png`]: static/cosmic-square-512.png
[`static/cosmic.svg`]: static/cosmic.svg
[`static/home/lib/host.tl`]: static/home/lib/host.tl
[`tests/page.tl`]: tests/page.tl
